require "test_helper"

class Utf8StorageTest < ActiveSupport::TestCase
  test "database stores text as UTF-8" do
    connection = ActiveRecord::Base.connection
    assert_equal "UTF8", connection.select_value("SHOW server_encoding")
    assert_equal "UTF8", connection.select_value("SHOW client_encoding")
  end

  test "accented and non-Latin text round-trips" do
    text = "Café – São Paulo “quoted” — Ayiti: lekòl, Ελλάδα, 東京, غزة"
    shelter = Shelter.first
    shelter.update_columns(notes: text)
    assert_equal text, shelter.reload.notes
  end

  test "character codes typed or pasted are stored as UTF-8 characters" do
    shelter = Shelter.first
    shelter.update!(notes: "Caf&#233; &#8211; we&#8217;re open &amp; serving")
    assert_equal "Café – we’re open & serving", shelter.reload.notes
    need = Need.create!(shelter: shelter, item: Item.first, urgency: 1, notes: "couldnâ€™t")
    assert_equal "couldn’t", need.reload.notes
  end
end
