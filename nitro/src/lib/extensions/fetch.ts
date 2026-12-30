/**
 * Many ISPs/regions reset TLS to nyaa.si / sukebei.nyaa.si (NSURLError -1200 / -9805).
 * Prefer public mirrors first; keep the original host as a last resort.
 */
const HOST_MIRRORS: Record<string, string[]> = {
  'sukebei.nyaa.si': ['sukebei.nyaa.net', 'sukebei.iss.one'],
  'nyaa.si': ['nyaa.iss.one']
}

/**
 * Nyaa/Sukebei episode filters use literal `+` (e.g. `"E01+"`). URL loaders treat
 * bare `+` as space, which turns the query into `"E01 "` / `" 01 "` and returns
 * unrelated torrents. Encode before fetch.
 */
function encodeQueryPluses(url: string): string {
  const i = url.indexOf('?')
  if (i < 0) return url
  return url.slice(0, i + 1) + url.slice(i + 1).replace(/\+/g, '%2B')
}

function swapHostname(url: string, host: string): string | null {
  const m = url.match(/^(https?:\/\/)([^/?#]+)(.*)$/i)
  if (!m) return null
  return `${m[1]}${host}${m[3]}`
}

function candidateUrls(url: string): string[] {
  const m = url.match(/^https?:\/\/([^/?#]+)/i)
  if (!m) return [encodeQueryPluses(url)]
  const hostname = m[1]!.toLowerCase()
  const mirrors = HOST_MIRRORS[hostname]
  const raw = mirrors?.length
    ? [url, ...mirrors.map((h) => swapHostname(url, h)!).filter(Boolean)]
    : [url]
  const seen = new Set<string>()
  const out: string[] = []
  for (const u of raw) {
    const fixed = encodeQueryPluses(u)
    if (seen.has(fixed)) continue
    seen.add(fixed)
    out.push(fixed)
  }
  return out
}

function hasAuthorization(headers: RequestInit['headers']): boolean {
  if (headers == null) return false
  if (typeof Headers !== 'undefined' && headers instanceof Headers) {
    return headers.has('Authorization')
  }
  if (Array.isArray(headers)) {
    return headers.some(([key]) => key.toLowerCase() === 'authorization')
  }
  return Object.keys(headers as Record<string, string>).some((key) => key.toLowerCase() === 'authorization')
}

/**
 * Native fetch for extension code + extension network calls.
 * NitroUI installs a native fetch that is not subject to WebView CORS.
 */
export async function saizenFetch(
  input: RequestInfo | URL,
  init?: RequestInit
): Promise<Response> {
  const url = typeof input === 'string' ? input : input instanceof URL ? input.href : input.url
  const urls = hasAuthorization(init?.headers) ? [encodeQueryPluses(url)] : candidateUrls(url)

  let lastFetchErr: unknown
  for (const candidate of urls) {
    try {
      return await fetch(candidate, init)
    } catch (e) {
      lastFetchErr = e
      if (candidate === urls[urls.length - 1]) break
    }
  }
  if (lastFetchErr) throw lastFetchErr
  return fetch(url, init)
}

/** Text helper for loading JSON catalogs / mappings. */
export async function saizenFetchJson<T>(url: string): Promise<T> {
  const res = await saizenFetch(url, { headers: { Accept: 'application/json' } })
  if (!res.ok) throw new Error(`HTTP ${res.status} for ${url}`)
  const text = await res.text()
  try {
    return JSON.parse(text) as T
  } catch {
    throw new Error(`Invalid JSON from ${url}`)
  }
}
