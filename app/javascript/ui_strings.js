// Interface text for scripts, in the page's language. The layout embeds the "js" section of
// config/locales/*.yml as JSON; t("map.facilities_count", { count: "1,204" }) fills %{count}.
let strings

export function t(key, vars = {}) {
  if (!strings) {
    try { strings = JSON.parse(document.getElementById("ui-strings")?.textContent || "{}") } catch (_) { strings = {} }
  }
  const value = key.split(".").reduce((node, part) => (node && typeof node === "object" ? node[part] : undefined), strings)
  if (typeof value !== "string") return key
  return value.replace(/%\{(\w+)\}/g, (_, name) => (name in vars ? String(vars[name]) : `%{${name}}`))
}
