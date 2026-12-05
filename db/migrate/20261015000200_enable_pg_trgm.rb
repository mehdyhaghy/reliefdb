# Trigram matching for "did you mean" search corrections (bug bash: typo-tolerant search).
class EnablePgTrgm < ActiveRecord::Migration[8.1]
  def change
    enable_extension "pg_trgm"
  end
end
