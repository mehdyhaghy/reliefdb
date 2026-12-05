// Resource Guide PDF: every facility of a filtered list printed in full, grouped by state, for
// people on the ground who will not go online (like the old site's resource book). Data comes
// from ResourceGuidePdf as JSON; strings are inserted as plain text, never evaluated as markup.
#let data = json(sys.inputs.at("data", default: "data.json"))
#let accent = rgb("#17665b")
#let muted = rgb("#546763")

#set document(title: data.title, author: "Relief Database")
#set text(font: "Go", size: 9pt, lang: "en")
#set par(leading: 0.5em, spacing: 0.6em)
#set page(
  paper: "us-letter",
  margin: (x: 1.6cm, top: 1.7cm, bottom: 1.6cm),
  header: context {
    if counter(page).get().first() > 1 {
      set text(7.5pt, fill: muted)
      [#data.title #h(1fr) #data.generated_at]
      v(-5pt)
      line(length: 100%, stroke: 0.4pt + muted.lighten(50%))
    }
  },
  footer: context {
    set text(7.5pt, fill: muted)
    [#if data.site_url != "" [Current details: #data.site_url] #h(1fr) Page #counter(page).display() of #counter(page).final().first()]
  },
)

#text(18pt, weight: "bold", fill: accent)[#data.title]
#if data.subtitle != "" { linebreak(); text(10pt)[#data.subtitle] }
#linebreak()
#text(8pt, fill: muted)[
  Generated #data.generated_at · #data.count open facilities
  #if data.truncated [ (the #data.count most recently updated of #data.total; narrow the filters to print the rest)]
  · closed facilities are not listed · call before you go: details change quickly
]
#v(-2pt)
#line(length: 100%, stroke: 0.8pt + accent)

#for state in data.states {
  block(sticky: true, above: 12pt, below: 6pt, width: 100%, fill: accent, inset: (x: 5pt, y: 4pt),
    text(10.5pt, weight: "bold", fill: white)[#state.name])
  for f in state.facilities {
    // The name and first details stay together; long notes may continue on the next page.
    block(sticky: true, above: 10pt, below: 4pt, width: 100%, {
      grid(columns: (1fr, auto), column-gutter: 8pt,
        text(11pt, weight: "bold", fill: accent)[#f.name],
        text(8.5pt, fill: muted)[#f.meta])
      if f.organization != "" and f.organization != f.name { text(fill: muted)[#f.organization] }
    })
    block(width: 100%, below: 0pt, {
      if f.address != "" { [#f.address]; linebreak() }
      if f.lines.len() > 0 {
        grid(columns: (auto, 1fr), column-gutter: 8pt, row-gutter: 3pt,
          ..f.lines.map(l => (text(weight: "bold")[#l.at(0)], [#l.at(1)])).flatten())
      }
      if f.notes.len() > 0 {
        v(3pt)
        for line in f.notes {
          if line == "" { v(4pt) } else { [#line]; linebreak() }
        }
      }
      if f.services.len() > 0 {
        v(3pt)
        [*Services offered:* #f.services.join("; ")]
        linebreak()
      }
      if f.campaigns.len() > 0 { [*Campaigns:* #f.campaigns.join("; ")]; linebreak() }
      text(7.5pt, fill: muted)[#if f.updated != "" [Updated #f.updated] #if f.url != "" [ · #f.url]]
      v(4pt)
      line(length: 100%, stroke: 0.4pt + muted.lighten(55%))
    })
  }
}
