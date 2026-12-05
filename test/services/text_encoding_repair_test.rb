require "test_helper"

class TextEncodingRepairTest < ActiveSupport::TestCase
  def repair(text, html: false) = TextEncodingRepair.repair(text, html: html)

  test "reverses double-encoded UTF-8" do
    assert_equal "couldn’t", repair("couldnâ€™t")
    assert_equal "Monday–Friday", repair("Mondayâ€“Friday")
    assert_equal "Café", repair("CafÃ©")
    assert_equal "Mayor’s", repair("MayorÂ’s")
    assert_equal repair("Ã¢â‚¬â„¢"), repair(repair("Ã¢â‚¬â„¢")), "repair is idempotent"
  end

  test "maps C1 control characters to Windows-1252 punctuation" do
    assert_equal "it’s", repair("it\u0092s")
  end

  test "repairs replacement characters from context and keeps ambiguous ones" do
    assert_equal "the Shelter’s volunteers", repair("the Shelter\uFFFDs volunteers")
    assert_equal "Workers – Local Lodge", repair("Workers \uFFFD Local Lodge")
    assert_equal "The “average” stay", repair("The \uFFFDaverage\uFFFD stay")
    assert_equal "the Christian Farmers’ Network", repair("the Christian Farmers\uFFFD Network")
    assert_equal "c/o Ash\uFFFD Cultural", repair("c/o Ash\uFFFD Cultural")
    assert_equal "Intro\n• More information", repair("Intro\n\uFFFD More information")
  end

  test "decodes entities in plain text only" do
    assert_equal "Food & Water", repair("Food &amp; Water")
    assert_equal "Food &amp; Water", repair("Food &amp; Water", html: true)
    assert_equal "<b>Café</b> &lt;tag&gt; &#39;x&#39; – é", repair("<b>Caf&#233;</b> &#60;tag&#62; &#39;x&#39; &#8211; &eacute;", html: true)
    assert_equal "D’Rozario", repair("D&#65533;Rozario")
    assert_equal "• scissors", repair("&#61550; scissors")
    assert_equal "ab", repair("a&#xD800;b")
  end

  test "leaves clean text untouched" do
    text = "Résumé – “quoted” text, 50% off & more"
    assert_same_text = repair(text)
    assert_equal text, assert_same_text
  end
end
