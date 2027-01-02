# Be sure to restart your server when you modify this file.

# Define an application-wide content security policy.
# See the Securing Rails Applications Guide for more information:
# https://guides.rubyonrails.org/security.html#content-security-policy-header

Rails.application.configure do
  config.content_security_policy do |policy|
    policy.default_src :self
    policy.font_src    :self, :data
    # OpenStreetMap tiles for maps (vector tiles are under connect_src); Google Analytics 4 beacons.
    policy.img_src     :self, :data, "https://tile.openstreetmap.org", "https://*.google-analytics.com", "https://*.googletagmanager.com"
    policy.object_src  :none
    # AG Grid from jsDelivr; GA4 loader.
    policy.script_src  :self, "https://cdn.jsdelivr.net", "https://www.googletagmanager.com"
    policy.style_src   :self, :unsafe_inline, "https://cdn.jsdelivr.net"
    policy.connect_src :self, "https://vector.openstreetmap.org", "https://*.google-analytics.com", "https://*.analytics.google.com", "https://*.googletagmanager.com"
    policy.frame_ancestors :none
  end

  # Generate session nonces for permitted importmap and inline scripts.
  config.content_security_policy_nonce_generator = ->(_request) { SecureRandom.base64(16) }
  config.content_security_policy_nonce_directives = %w[script-src]

  # Report violations without enforcing the policy (safe rollout).
  config.content_security_policy_report_only = true
end
