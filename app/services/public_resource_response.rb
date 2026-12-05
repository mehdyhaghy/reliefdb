# The answer the public JSON API and the MCP tools give for a search or one facility: results with
# the safety notice, the source and the donation link, or an error. What an anonymous visitor sees
# (PublicResourceSearch). Field values and labels are in English.
class PublicResourceResponse
  NOTICE = "Information is entered by volunteers and facilities and changes quickly. Contact a facility before travelling.".freeze
  PARAMS = %i[q need type near country lat lng limit].freeze

  Result = Data.define(:status, :body) do
    def ok? = status == :ok
  end

  # source: "api" or "mcp", for the admin search-term list.
  def initialize(site_url:, site_settings:, source:)
    @site_url, @site_settings, @source = site_url.chomp("/"), site_settings, source
  end

  def facilities(params)
    search(:facilities, params) { |search| search.facilities(query: params[:q], type: params[:type]) }
  end

  def availability(params)
    return error(:unprocessable_entity, "Say what is needed, for example need=water.") if params[:need].blank?
    search(:availability, params) { |search| search.availability(need: params[:need], type: params[:type]) }
  end

  def facility(id)
    result = PublicResourceSearch.new(base_url: @site_url).details(id)
    return error(:not_found, "No public facility with that id.") unless result
    Result.new(:ok, { result: result, notice: NOTICE, source: source_link, support: support })
  end

  private

  def search(kind, params)
    params = params.to_h.symbolize_keys.slice(*PARAMS)
    if params[:type].present? && PublicResourceSearch.type_id(params[:type]).nil?
      return Result.new(:unprocessable_entity, { error: "Unknown facility type.", types: PublicResourceSearch.public_types })
    end
    place = origin(params)
    return error(:not_found, "Place not found: #{params[:near].to_s.squish.first(120)}") if place == :not_found
    term = (params[:q] || params[:need]).to_s
    SearchTerm.track("#{@source}_#{kind}", term) if term.present?
    results = yield PublicResourceSearch.new(origin: place, base_url: @site_url, limit: params[:limit])
    Result.new(:ok, {
      query: params.transform_values(&:to_s).compact_blank,
      place: place&.slice(:label, :lat, :lng),
      count: results.size,
      results: results,
      notice: NOTICE,
      source: source_link,
      support: support
    }.compact)
  end

  # { lat:, lng:, label: } from lat/lng or a typed place; :not_found when the place is unknown.
  def origin(params)
    if params[:lat].present? && params[:lng].present?
      lat, lng = Float(params[:lat], exception: false), Float(params[:lng], exception: false)
      return { lat: lat, lng: lng, label: "#{lat}, #{lng}" } if lat&.between?(-90, 90) && lng&.between?(-180, 180)
    end
    return if params[:near].blank?
    PlaceLocator.locate(params[:near], country: params[:country]) || :not_found
  end

  def error(status, message) = Result.new(status, { error: message })

  def source_link = { name: @site_settings.site_title, url: @site_url }

  def support
    url = @site_settings.donate_url.presence || "#{@site_url}/about/donate"
    { message: "#{@site_settings.site_title} is run by volunteers. Donations keep this directory online.", donate_url: url }
  end
end
