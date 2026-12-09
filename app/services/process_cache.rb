# A few seconds of in-process memory in front of Rails.cache for small values read on every
# request (site settings, facility type colors), so pages skip a Valkey round trip each.
# Deleting a key here and in Rails.cache makes this process see a change at once; other
# processes (the standby during a deploy) see it within TTL.
module ProcessCache
  TTL = 5.seconds
  STORE = Concurrent::Map.new

  def self.fetch(key)
    now = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    entry = STORE[key]
    return entry[1] if entry && entry[0] > now
    value = yield
    STORE[key] = [ now + TTL.to_f, value ]
    value
  end

  def self.delete(key)
    STORE.delete(key)
  end

  def self.clear
    STORE.clear
  end
end
