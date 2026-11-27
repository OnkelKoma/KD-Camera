Locales = Locales or {}

function L(key, ...)
    local lang = Locales[Config.Locale] or Locales.en or {}
    local str = lang[key] or (Locales.en and Locales.en[key]) or key
    if select('#', ...) > 0 then
        local ok, res = pcall(string.format, str, ...)
        if ok then return res end
    end
    return str
end

function LocaleTable()
    local out = {}
    for k, v in pairs(Locales.en or {}) do out[k] = v end
    for k, v in pairs(Locales[Config.Locale] or {}) do out[k] = v end
    return out
end
