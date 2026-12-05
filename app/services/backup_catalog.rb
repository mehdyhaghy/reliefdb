class BackupCatalog
  NAME = /\A(database-\d{8}T\d{6}Z\.dump|app-\d{8}T\d{6}Z\.tar\.gz)\z/

  def directory
    Pathname.new(ENV.fetch("BACKUP_DIRECTORY", Rails.root.join("storage/backups").to_s))
  end

  def files
    return [] unless directory.directory?
    directory.children.filter_map do |path|
      next unless safe_file?(path)
      { name: path.basename.to_s, path: path, kind: path.basename.to_s.start_with?("database-") ? "Database" : "App folder",
        size: path.size, created_at: Time.strptime(path.basename.to_s.split("-", 2).last.split(".").first, "%Y%m%dT%H%M%S%Z").utc }
    rescue ArgumentError, Errno::ENOENT
      nil
    end.sort_by { |file| file[:created_at] }.reverse
  end

  def status
    JSON.parse(directory.join("status.json").read)
  rescue Errno::ENOENT, JSON::ParserError
    {}
  end

  private

  def safe_file?(path)
    NAME.match?(path.basename.to_s) && !path.symlink? && path.file? && path.size.positive?
  end
end
