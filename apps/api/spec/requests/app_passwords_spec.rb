require "rails_helper"

RSpec.describe "App passwords", type: :request do
  let(:user) { create_user(role: "editor") }

  it "creates one, shows the password once, lists and revokes it" do
    post "/api/v1/app_passwords", params: { name: "  Studio iMac Finder " }, headers: auth_headers(user), as: :json

    expect(response).to have_http_status(:created)
    expect(json).to include("name" => "Studio iMac Finder", "password" => start_with("dcubby_app_"))
    created = json

    get "/api/v1/app_passwords", headers: auth_headers(user)
    expect(json).to eq([ created.except("password").merge("last_used_at" => nil) ])

    delete "/api/v1/app_passwords/#{created['id']}", headers: auth_headers(user)
    expect(response).to have_http_status(:no_content)
    expect(AppPassword.authenticate(user.email, created["password"])).to be_nil

    get "/api/v1/app_passwords", headers: auth_headers(user)
    expect(json).to eq([])
  end

  it "needs a name" do
    post "/api/v1/app_passwords", params: { name: " " }, headers: auth_headers(user), as: :json
    expect(response).to have_http_status(:unprocessable_content)
  end

  it "only shows and revokes the user's own" do
    theirs = create_user.app_passwords.create!(name: "Theirs")

    get "/api/v1/app_passwords", headers: auth_headers(user)
    expect(json).to eq([])

    delete "/api/v1/app_passwords/#{theirs.id}", headers: auth_headers(user)
    expect(response).to have_http_status(:not_found)
    expect(theirs.reload.revoked_at).to be_nil
  end

  describe "AppPassword.authenticate" do
    let!(:app_password) { user.app_passwords.create!(name: "Finder") }

    it "takes the account email, in any case, with the app password" do
      expect(AppPassword.authenticate(user.email.upcase, app_password.password)).to eq(user)
      expect(app_password.reload.last_used_at).to be_present
    end

    it "never takes the account password" do
      expect(AppPassword.authenticate(user.email, DCubbySpecHelpers::PASSWORD)).to be_nil
    end

    it "refuses another user's email with this app password" do
      expect(AppPassword.authenticate(create_user.email, app_password.password)).to be_nil
    end

    it "refuses disabled users" do
      user.disable!
      expect(AppPassword.authenticate(user.email, app_password.password)).to be_nil
    end

    it "revokes them all when the password changes, the account is disabled or token_version is bumped" do
      user.update!(password: "another-long-password")
      expect(app_password.reload.revoked_at).to be_present

      second = user.app_passwords.create!(name: "Windows")
      user.update!(token_version: user.token_version + 1)
      expect(second.reload.revoked_at).to be_present

      third = user.app_passwords.create!(name: "Cyberduck")
      user.disable!
      expect(third.reload.revoked_at).to be_present
    end
  end
end
