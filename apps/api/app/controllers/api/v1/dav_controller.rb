module Api
  module V1
    # Sign-in and permissions for WebDAV drop folders. The dav service (docker/dav) speaks
    # the protocol; before each request it asks `authorize`, and it sends /dav and /dav/
    # (the list of drop folders) to `root`.
    #
    # People sign in with their account email and an app password (never the account
    # password). Each person is served only their own directory of the folder's drop area,
    # so they see their own uploads and nobody else's.
    class DavController < BaseController
      skip_before_action :authenticate_user!

      REALM = "D-cubby".freeze
      # What a drop folder supports. PROPPATCH is accepted and ignored by the dav service;
      # DELETE, MOVE and COPY only reach the user's own files (their directory is the root).
      FOLDER_METHODS = %w[OPTIONS GET HEAD PROPFIND PROPPATCH PUT MKCOL LOCK UNLOCK DELETE MOVE COPY].freeze
      ROOT_METHODS = %w[OPTIONS GET HEAD PROPFIND].freeze
      # Coalesces "refused" notifications: one per folder, address and reason in this window.
      REFUSAL_NOTICE_WINDOW = 15.minutes
      # And "dropped" ones: one per user and file (clients retry, and resume with more PUTs).
      DROP_NOTICE_WINDOW = 10.minutes

      # GET /api/v1/dav/authorize (Caddy forward_auth). X-Forwarded-Method and
      # X-Forwarded-Uri describe the client's request. 200 carries X-Dcubby-Dav-Root (the
      # directory to serve) and X-Dcubby-Dav-Prefix (the URL path it is served at).
      def authorize
        slug = forwarded_path[%r{\A/dav/([^/]+)}, 1]
        return head(:not_found) if slug.blank?

        folder = Dam::WatchedFolder.find_by(tenant: Organization.current, dav_slug: slug)
        user = sign_in(folder)
        return if performed?
        return head(:not_found) if folder.nil?

        unless folder.drop_allowed?(user)
          refuse(folder, "#{user.email} may not drop into this folder", email: user.email)
          return render_error("You can't drop files into this folder.", :forbidden)
        end
        return method_not_allowed(FOLDER_METHODS) unless forwarded_method.in?(FOLDER_METHODS)
        return if %w[MOVE COPY].include?(forwarded_method) && !destination_inside?(slug)
        return if forwarded_method == "PUT" && !put_fits?(folder, user)

        user_dir = folder.drop_dir_for(user)
        FileUtils.mkdir_p(user_dir)
        response.headers["X-Dcubby-Dav-Root"] = user_dir
        response.headers["X-Dcubby-Dav-Prefix"] = "/dav/#{slug}"
        head :ok
      end

      # /dav and /dav/, sent here by the dav service as a GET with the client's method in
      # X-Forwarded-Method (Puma refuses PROPFIND): the drop folders the user may drop
      # into, as WebDAV collections.
      def root
        return dav_options(ROOT_METHODS) if forwarded_method == "OPTIONS"
        return method_not_allowed(ROOT_METHODS) unless forwarded_method.in?(ROOT_METHODS)

        user = sign_in(nil)
        return if performed?

        folders = Dam::WatchedFolder.where(tenant: Organization.current, network_drops: true).order(:name)
                                    .select { |folder| folder.drop_allowed?(user) }
        render body: multistatus(folders), status: :multi_status, content_type: "application/xml; charset=utf-8"
      end

      private

      # The client's request, as forwarded by the dav service.
      def forwarded_method = (request.headers["X-Forwarded-Method"].presence || request.method).upcase

      def forwarded_path
        uri = request.headers["X-Forwarded-Uri"].presence || request.path
        URI::DEFAULT_PARSER.unescape(uri.split("?").first.to_s)
      end

      # The user for the request's Basic credentials, or renders 401 or 429.
      def sign_in(folder)
        email, password = ActionController::HttpAuthentication::Basic.user_name_and_password(request) if basic_auth?
        ip = request.remote_ip

        if DavAuthThrottle.blocked?(ip: ip, email: email)
          Rails.logger.warn("[dav] sign-in blocked (too many failures) email=#{email.inspect} ip=#{ip}")
          response.headers["Retry-After"] = "300"
          return render_error("Too many failed sign-ins. Try again in a few minutes.", :too_many_requests)
        end
        return unauthorized if email.blank?

        user = AppPassword.authenticate(email, password)
        return user if user

        DavAuthThrottle.record_failure(ip: ip, email: email)
        refuse(folder, "wrong email or app password for #{email}", email: email)
        unauthorized
      end

      def basic_auth? = request.authorization.to_s.start_with?("Basic ")

      def unauthorized
        response.headers["WWW-Authenticate"] = %(Basic realm="#{REALM}", charset="UTF-8")
        render_error("Sign in with your email and an app password (Account → App passwords).", :unauthorized)
      end

      def method_not_allowed(allowed)
        response.headers["Allow"] = allowed.join(", ")
        head :method_not_allowed
      end

      def dav_options(allowed)
        response.headers["DAV"] = "1, 2"
        response.headers["Allow"] = allowed.join(", ")
        response.headers["MS-Author-Via"] = "DAV"
        head :ok
      end

      # MOVE and COPY stay inside the user's own area of the same folder.
      def destination_inside?(slug)
        path = URI.parse(request.headers["Destination"].to_s).path.to_s
        return true if URI::DEFAULT_PARSER.unescape(path).start_with?("/dav/#{slug}/")

        render_error("Files can only be moved within the same drop folder.", :forbidden)
        false
      rescue URI::InvalidURIError
        render_error("Invalid Destination header.", :bad_request)
        false
      end

      # Refuses an upload over the folder's size limit (413) or one that would nearly fill
      # the disk (507). Records the upload in the folder's notifications otherwise.
      def put_fits?(folder, user)
        size = upload_size
        if size && size > folder.max_file_size_bytes
          render_error("This file is larger than the folder's limit of #{folder.max_file_size_display}.", :content_too_large)
          return false
        end

        free = NetworkDrops.free_bytes
        if free && free - size.to_i < NetworkDrops.reserve_bytes
          Rails.logger.error("[dav] refused upload: drop volume nearly full (#{free} bytes free)")
          render_error("The server is nearly out of space.", :insufficient_storage)
          return false
        end

        record_drop(folder, user, size)
        true
      end

      # The dav service passes the client's Content-Length on as X-Dcubby-Content-Length
      # (the auth request has no body).
      def upload_size
        # Finder's chunked uploads give the real total only in X-Expected-Entity-Length.
        %w[X-Expected-Entity-Length X-Dcubby-Content-Length Content-Length].each do |header|
          value = Integer(request.headers[header].to_s, exception: false)
          return value if value&.positive?
        end
        nil
      end

      # Finder and Windows create an empty file before writing it, and write clutter
      # (._*, .DS_Store) the scanner ignores: neither is worth a notification. The files of a
      # document that is a folder (Letter.pages/Index.zip) count as one drop, of that document.
      def record_drop(folder, user, size)
        name = File.basename(forwarded_path)
        return if size.nil? || Dam::WatchedFolderFiles.ignored?(name)

        dropped_path = forwarded_path
        parts = forwarded_path.split("/")
        package = parts[0...-1].index { |part| Dam::WatchedFolderFiles.package?(part) }
        dropped_path, name, size = parts[0..package].join("/"), parts[package], nil if package

        Rails.logger.info("[dav] upload user=#{user.id} folder=#{folder.id} file=#{name.inspect} size=#{size} ip=#{request.remote_ip}")
        notice_key = "dav_dropped:#{folder.id}:#{user.id}:#{dropped_path}"
        return unless NetworkDrops.cache.write(notice_key, true, expires_in: DROP_NOTICE_WINDOW, unless_exist: true)

        Dam::WatchFolderNotification.create_file_dropped(folder, user: user, file_name: name, size: size, ip: request.remote_ip)
      end

      def refuse(folder, reason, email:)
        ip = request.remote_ip
        Rails.logger.warn("[dav] refused folder=#{folder&.id.inspect} ip=#{ip} #{reason}")
        return if folder.nil?

        notice_key = "dav_refused:#{folder.id}:#{ip}:#{reason}"
        return unless NetworkDrops.cache.write(notice_key, true, expires_in: REFUSAL_NOTICE_WINDOW, unless_exist: true)

        Dam::WatchFolderNotification.create_drop_refused(folder, reason: reason, ip: ip, email: email)
      end

      def multistatus(folders)
        entries = [ dav_response("/dav/", "D-cubby", Time.current) ]
        if request.headers["Depth"] != "0"
          entries += folders.map { |folder| dav_response("/dav/#{folder.dav_slug}/", folder.name, folder.updated_at) }
        end
        <<~XML
          <?xml version="1.0" encoding="utf-8"?>
          <D:multistatus xmlns:D="DAV:">
          #{entries.join("\n")}
          </D:multistatus>
        XML
      end

      def dav_response(href, name, modified)
        <<~XML.chomp
          <D:response>
            <D:href>#{ERB::Util.html_escape(href)}</D:href>
            <D:propstat>
              <D:prop>
                <D:displayname>#{ERB::Util.html_escape(name)}</D:displayname>
                <D:resourcetype><D:collection/></D:resourcetype>
                <D:getlastmodified>#{modified.httpdate}</D:getlastmodified>
              </D:prop>
              <D:status>HTTP/1.1 200 OK</D:status>
            </D:propstat>
          </D:response>
        XML
      end
    end
  end
end
