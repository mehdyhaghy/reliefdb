require "caxlsx"

# One-sheet Excel workbook of a list exactly as filtered on screen, set up for printing as a
# call list: landscape, fit to the page width, header row repeated on every page.
class ListSpreadsheet
  CELL_LIMIT = FacilitySpreadsheet::CELL_LIMIT
  CONTROL_CHARS = FacilitySpreadsheet::CONTROL_CHARS
  MAX_ROWS = 10_000

  # rows: arrays of cell values in header order; title and subtitle go above the table.
  def initialize(sheet_name:, title:, subtitle: nil, headers:, rows:)
    @sheet_name = sheet_name.first(31)
    @title = title
    @subtitle = subtitle
    @headers = headers
    @rows = rows
  end

  def render
    package = Axlsx::Package.new
    workbook = package.workbook
    workbook.add_worksheet(name: @sheet_name) do |sheet|
      bold = sheet.styles.add_style(b: true, sz: 14)
      muted = sheet.styles.add_style(fg_color: "52615C", sz: 10)
      header = sheet.styles.add_style(b: true, bg_color: "17665B", fg_color: "FFFFFF")
      wrap = sheet.styles.add_style(alignment: { wrap_text: true, vertical: :top })
      sheet.add_row [ @title ], style: bold, escape_formulas: true
      sheet.add_row [ @subtitle ], style: muted, escape_formulas: true if @subtitle.present?
      header_row = sheet.rows.size
      sheet.add_row @headers, style: header, escape_formulas: true
      count = 0
      @rows.each do |row|
        break if count >= MAX_ROWS
        # escape_formulas: a cell starting with = + - @ stays text instead of running in Excel.
        sheet.add_row row.map { |cell| clean(cell) }, style: wrap, types: [ :string ] * @headers.size, escape_formulas: true
        count += 1
      end
      last = Axlsx.cell_r(@headers.size - 1, header_row + count)
      sheet.auto_filter = "A#{header_row + 1}:#{last}"
      sheet.sheet_view.pane { |pane| pane.state = :frozen; pane.top_left_cell = "A#{header_row + 2}"; pane.y_split = header_row + 1 }
      sheet.column_widths(*@headers.map { |name| [ [ name.length + 4, 14 ].max, 40 ].min })
      sheet.page_setup.set(orientation: :landscape, fit_to_width: 1, fit_to_height: 0)
      sheet.print_options.grid_lines = true
      workbook.add_defined_name("'#{@sheet_name}'!$#{header_row + 1}:$#{header_row + 1}", local_sheet_id: sheet.index, name: "_xlnm.Print_Titles")
    end
    package.to_stream.read
  end

  private

  def clean(value)
    text = value.is_a?(Time) || value.is_a?(Date) ? value.to_date.iso8601 : value.to_s
    text.gsub(CONTROL_CHARS, "").gsub(/\r\n?/, "\n").strip.first(CELL_LIMIT)
  end
end
