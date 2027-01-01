require "open3"

# Free space on the disk that holds a folder.
module FreeSpace
  module_function

  # Bytes free, or nil when it can't be read. `df -Pk` works with GNU and BusyBox, and no
  # shell is involved.
  def bytes(path)
    out, status = Open3.capture2("df", "-Pk", path.to_s, err: File::NULL)
    return unless status.success?

    available_kb = out.lines.last.to_s.split[3]
    Integer(available_kb, exception: false)&.*(1024)
  rescue SystemCallError
    nil
  end
end
