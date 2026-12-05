# The public MCP endpoint (McpController): errors go to the Rails error reporter, and each call's
# method, tool, client, error and duration are kept for the request, for Admin › Activity and the log.
Rails.application.config.after_initialize do
  MCP.configure do |config|
    config.exception_reporter = ->(error, context) { Rails.error.report(error, handled: true, context: { mcp: context.to_h.slice(:request).to_s.first(500) }) }
    config.around_request = lambda do |data, &request|
      (Current.mcp_calls ||= []) << data
      request.call
    end
  end
end
