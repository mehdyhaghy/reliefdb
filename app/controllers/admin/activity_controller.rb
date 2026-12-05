# Admin-only overview of recent activity: updates, editors, stale records, searches, agent requests.
module Admin
  class ActivityController < ApplicationController
    def index
      @title = I18n.t("admin.activity.index.title")
      report = ActivityReport.new
      @tiles = report.tiles
      @per_day = report.facility_updates_per_day
      @recent = report.recent_changes
      @editors = report.top_editors
      @searches = report.top_searches
      @agent_tools = AgentCall.by_tool
      @agent_clients = AgentCall.top_clients
    end
  end
end
