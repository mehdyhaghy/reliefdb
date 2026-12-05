# Public, read-only JSON search for agents and other tools, so they need not scrape pages.
# Returns what the public site shows an anonymous visitor (see PublicResourceResponse).
#   GET /api/facilities?q=&type=&near=&lat=&lng=&limit=
#   GET /api/availability?need=&type=&near=&lat=&lng=&limit=
#   GET /api/facilities/:id (one facility in full, using the id from a search result)
module Api
  class ResourcesController < ApplicationController
    # Agents get English field values and labels regardless of the visitor's language.
    around_action { |_, action| I18n.with_locale(:en, &action) }
    TOO_MANY = lambda do
      AgentCall.record(channel: "api", tool: AgentCall::RATE_LIMITED, client: AgentCall.client_from(request.user_agent), error: true)
      render json: { error: "Too many requests; wait a minute and try again." }, status: :too_many_requests
    end
    rate_limit to: 30, within: 1.minute, with: TOO_MANY
    around_action :record_call

    def facilities
      respond answer.facilities(search_params)
    end

    def facility
      respond answer.facility(params[:id])
    end

    def availability
      respond answer.availability(search_params)
    end

    private

    def answer = PublicResourceResponse.new(site_url: helpers.site_url, site_settings: helpers.site_settings, source: "api")

    def search_params = params.permit(*PublicResourceResponse::PARAMS).to_h

    def respond(result)
      expires_in 5.minutes, public: true if result.ok?
      render json: result.body, status: result.status
    end

    # Admin › Activity counts calls per day, endpoint and client; no address is kept.
    def record_call
      started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      yield
    ensure
      AgentCall.record(channel: "api", tool: action_name, client: AgentCall.client_from(request.user_agent),
                       ms: ((Process.clock_gettime(Process::CLOCK_MONOTONIC) - started) * 1000).round,
                       error: response.status >= 400) unless response.status == 429
    end
  end
end
