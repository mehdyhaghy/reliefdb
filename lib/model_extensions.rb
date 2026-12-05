module ModelExtensions
  def access(attr, user)
    if sensitive_access?(attr)
      send(attr, user)
    else
      send(attr)
    end
  end

  def sensitive_access?(attr)
    [ :updated_by, :updated_by_id ].include?(attr.to_sym)
  end

  def updated_by(user)
    sensitive_access("updated_by", user)
  end

  def updated_by_id(user)
    sensitive_access("updated_by_id", user)
  end

  def sensitive_access(attr, user, bypass = false)
    val = read_attribute(attr)
    if bypass
      return val
    end
    if val.nil? or val == ""
      ""
    else
      if user and user.priv_read_sensitive
        val
      elsif respond_to?("trust_user?") and trust_user?(user)
        val
      else
        "(hidden)"
      end
    end
  end

  ### Before_save filters
  def check_updated_by
    if not @updated_updated_by
      false
    else
      true
    end
  end


  def set_updated_by(user)
    if user
      self.updated_by_id = user.id
      @updated_updated_by = true
    end
  end

  def safe_upd_by
    updated_by_id = self.read_attribute(:updated_by_id)
    if updated_by_id
      begin
        user = User.find(updated_by_id)
        if user && user.respond_to?(:initials)
          user.initials
        elsif user
          user.to_s
        else
          ""
        end
      rescue ActiveRecord::RecordNotFound
        "User ##{updated_by_id} (deleted)"
      end
    else
      ""
    end
  end

  def sanitize_sql(str)
    ActiveRecord::Base.public_sanitize_sql(str)
  end
end

class ActiveRecord::Base
  include ModelExtensions

  def self.public_sanitize_sql(str)
    sanitize_sql(str)
  end

  # Class methods have to go here
  def self.display_columns
    @display_columns ||= content_columns.reject { |c| c.name == "lock_version" }
  end
  def self.list_columns
    @list_columns ||= display_columns.reject { |c| c.name =~ /ted_at$/ || c.type == :text || c.type == :float }
  end
end

class LevelSetting
  @levels = {}

  def initialize(val)
    @val = val.to_i
  end

  def to_i
    @val
  end

  def to_s
    #    @val.to_s
    name
  end

  def name
    self.class.levels[@val]
  end

  def ==(val)
    val.to_i == @val
  end

  def next
    ary = self.class.levels.keys.sort
    ary[ary.index(to_i) + 1]
  end

  def self.levels
    @levels
  end

  def self.nameof(level)
    @levels[level]
  end
end

class YesNoUnknown < LevelSetting
  @levels = { 0 => "Unknown", 1 => "No", 2 => "Yes" }
end

class ColoredLevelSetting < LevelSetting
  @colors = {}

  def self.colors
    @colors
  end

  def color
    if self.class.colors[to_i]
      self.class.colors[to_i]
    else
      "#000000"
    end
  end

  def colored
    s = ERB::Util.html_escape(to_s)
    ('<span style="color:' + color + '">' + s + "</span>").html_safe
  end

  def bgcolor
    if self.class.colors[to_i]
      self.class.colors[to_i]
    else
      "#FFFFFF"
    end
  end

  def bgcolored
    s = ERB::Util.html_escape(to_s)
    ('<span style="white-space:nowrap;background-color:' + bgcolor + '">' + s + "</span>").html_safe
  end
end

class ErrorAdded < StandardError
end
class ErrorAddedOnAttributeAssignment < ErrorAdded
end
