///|
/// Build the static GitHub Pages catalog site for moonbit-step (`_site/`).
///
/// Discovers every top-level example (`examples/<NN>-*`) AND every component
/// example from `./run-example.sh --list`, generates each example's detailed STEP
/// model via `./run-example.sh` (with smart two-tier caching via `--cache-from`),
/// converts it to an OCCT-tessellated `assembly.glb` via `scripts/step_to_glb.py`,
/// renders an isometric PNG thumbnail via `solidcraft-cli snapshot` (falling back
/// to `moon run scripts/render-step -- ...`), writes `_site/manifest.json`, and
/// generates:
///   - `_site/index.html` — searchable catalog grid (Examples + Component Library)
///   - `_site/examples/<dir>/index.html` — interactive 3D glTF viewer (+ Full Screen)
///   - `_site/components/<name>/index.html` — interactive 3D glTF viewer (+ Full Screen)
///
/// Existing `_site/api/` (or `<cache-from>/api/`) is always preserved across builds.

///|
const MANIFEST_SCHEMA : Int32 = 1

///|
const CATALOG_CSS : String =
  #|:root {
  #|  --bg: #f6f8fa;
  #|  --surface: #ffffff;
  #|  --fg: #1f2328;
  #|  --muted: #59636e;
  #|  --border: #d0d7de;
  #|  --accent: #0969da;
  #|  --shadow: 0 2px 10px rgba(31, 35, 40, 0.06);
  #|  --shadow-hover: 0 10px 28px rgba(9, 105, 218, 0.14);
  #|}
  #|@media (prefers-color-scheme: dark) {
  #|  :root {
  #|    --bg: #0d1117;
  #|    --surface: #161b22;
  #|    --fg: #e6edf3;
  #|    --muted: #8b949e;
  #|    --border: #30363d;
  #|    --accent: #58a6ff;
  #|    --shadow: 0 2px 12px rgba(0, 0, 0, 0.35);
  #|    --shadow-hover: 0 12px 30px rgba(88, 166, 255, 0.18);
  #|  }
  #|}
  #|* { box-sizing: border-box; }
  #|body {
  #|  margin: 0;
  #|  background: var(--bg);
  #|  color: var(--fg);
  #|  font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Helvetica, Arial, sans-serif;
  #|  line-height: 1.55;
  #|}
  #|header.hero {
  #|  max-width: 1240px;
  #|  margin: 0 auto;
  #|  padding: 2.5rem 1.5rem 1.25rem;
  #|}
  #|.hero-top {
  #|  display: flex;
  #|  flex-wrap: wrap;
  #|  align-items: baseline;
  #|  justify-content: space-between;
  #|  gap: 1rem;
  #|}
  #|.hero h1 { margin: 0; font-size: 2.1rem; font-weight: 700; letter-spacing: -0.02em; }
  #|.hero-links { display: flex; gap: 0.75rem; align-items: center; }
  #|.pill {
  #|  display: inline-flex;
  #|  align-items: center;
  #|  gap: 0.35rem;
  #|  padding: 0.32rem 0.75rem;
  #|  border: 1px solid var(--border);
  #|  border-radius: 999px;
  #|  background: var(--surface);
  #|  color: var(--fg);
  #|  font-size: 0.85rem;
  #|  font-weight: 550;
  #|  text-decoration: none;
  #|}
  #|.pill:hover { border-color: var(--accent); color: var(--accent); }
  #|.hero p.subtitle { margin: 0.55rem 0 1.2rem; color: var(--muted); max-width: 760px; font-size: 1.02rem; }
  #|.search-bar {
  #|  width: 100%;
  #|  max-width: 440px;
  #|  padding: 0.55rem 0.9rem;
  #|  border: 1px solid var(--border);
  #|  border-radius: 9px;
  #|  background: var(--surface);
  #|  color: var(--fg);
  #|  font: inherit;
  #|  font-size: 0.95rem;
  #|}
  #|.search-bar:focus { outline: 2px solid var(--accent); border-color: var(--accent); }
  #|main { max-width: 1240px; margin: 0 auto; padding: 0.5rem 1.5rem 4rem; }
  #|h2.section-heading {
  #|  margin: 2rem 0 1rem;
  #|  font-size: 1.35rem;
  #|  font-weight: 650;
  #|  padding-bottom: 0.35rem;
  #|  border-bottom: 1px solid var(--border);
  #|}
  #|h2.section-heading:first-of-type { margin-top: 0.75rem; }
  #|.grid {
  #|  display: grid;
  #|  grid-template-columns: repeat(auto-fill, minmax(260px, 1fr));
  #|  gap: 1.15rem;
  #|}
  #|.card {
  #|  display: flex;
  #|  flex-direction: column;
  #|  border: 1px solid var(--border);
  #|  border-radius: 12px;
  #|  overflow: hidden;
  #|  background: var(--surface);
  #|  color: inherit;
  #|  text-decoration: none;
  #|  box-shadow: var(--shadow);
  #|  transition: transform 0.16s ease, box-shadow 0.16s ease, border-color 0.16s ease;
  #|}
  #|.card:hover { transform: translateY(-3px); border-color: var(--accent); box-shadow: var(--shadow-hover); }
  #|.thumb-wrap {
  #|  position: relative;
  #|  aspect-ratio: 4 / 3;
  #|  background: radial-gradient(circle at 50% 45%, rgba(100, 145, 210, 0.14), transparent 75%);
  #|  display: flex;
  #|  align-items: center;
  #|  justify-content: center;
  #|  overflow: hidden;
  #|  border-bottom: 1px solid var(--border);
  #|}
  #|.thumb-wrap img { width: 100%; height: 100%; object-fit: contain; display: block; }
  #|.thumb-badge {
  #|  position: absolute;
  #|  top: 0.5rem;
  #|  right: 0.5rem;
  #|  padding: 0.18rem 0.55rem;
  #|  border-radius: 999px;
  #|  background: var(--accent);
  #|  color: #ffffff;
  #|  font-size: 0.72rem;
  #|  font-weight: 650;
  #|  letter-spacing: 0.02em;
  #|  box-shadow: 0 2px 6px rgba(0, 0, 0, 0.25);
  #|  pointer-events: none;
  #|}
  #|.thumb-placeholder { color: var(--muted); font-size: 0.88rem; }
  #|.card-body { padding: 0.9rem 1rem 1rem; display: flex; flex-direction: column; gap: 0.3rem; flex: 1; }
  #|.card-tag {
  #|  font-family: ui-monospace, SFMono-Regular, Menlo, Monaco, Consolas, monospace;
  #|  font-size: 0.76rem;
  #|  color: var(--accent);
  #|  font-weight: 600;
  #|}
  #|.card-title { margin: 0; font-size: 1.04rem; font-weight: 650; }
  #|.card-desc {
  #|  margin: 0;
  #|  font-size: 0.86rem;
  #|  color: var(--muted);
  #|  display: -webkit-box;
  #|  -webkit-line-clamp: 3;
  #|  -webkit-box-orient: vertical;
  #|  overflow: hidden;
  #|}
  #|footer {
  #|  max-width: 1240px;
  #|  margin: 0 auto;
  #|  padding: 1.5rem;
  #|  border-top: 1px solid var(--border);
  #|  color: var(--muted);
  #|  font-size: 0.85rem;
  #|  display: flex;
  #|  flex-wrap: wrap;
  #|  justify-content: space-between;
  #|  gap: 0.75rem;
  #|}
  #|footer a { color: var(--accent); text-decoration: none; }
  #|footer a:hover { text-decoration: underline; }
  #|

///|
const DETAIL_PAGE_CSS : String =
  #|:root {
  #|  --bg: #ffffff;
  #|  --fg: #1f2328;
  #|  --muted: #59636e;
  #|  --border: #d0d7de;
  #|  --accent: #0969da;
  #|  --code-bg: #f6f8fa;
  #|}
  #|@media (prefers-color-scheme: dark) {
  #|  :root {
  #|    --bg: #0d1117;
  #|    --fg: #e6edf3;
  #|    --muted: #8b949e;
  #|    --border: #30363d;
  #|    --accent: #58a6ff;
  #|    --code-bg: #161b22;
  #|  }
  #|}
  #|* { box-sizing: border-box; }
  #|body {
  #|  max-width: 1040px;
  #|  margin: 0 auto;
  #|  padding: 1.75rem 1.5rem 3.5rem;
  #|  background: var(--bg);
  #|  color: var(--fg);
  #|  font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Helvetica, Arial, sans-serif;
  #|  line-height: 1.6;
  #|}
  #|nav.gh-pages-nav {
  #|  display: flex;
  #|  flex-wrap: wrap;
  #|  align-items: center;
  #|  justify-content: space-between;
  #|  gap: 0.75rem;
  #|  margin-bottom: 1.25rem;
  #|  padding-bottom: 0.7rem;
  #|  border-bottom: 1px solid var(--border);
  #|  font-size: 0.9rem;
  #|}
  #|nav.gh-pages-nav a { color: var(--accent); text-decoration: none; font-weight: 600; }
  #|nav.gh-pages-nav a:hover { text-decoration: underline; }
  #|h1 { margin: 0 0 0.4rem; font-size: 1.9rem; font-weight: 700; }
  #|p.desc { margin: 0 0 1rem; color: var(--muted); font-size: 1rem; }
  #|pre.cmd {
  #|  margin: 0 0 1.25rem;
  #|  padding: 0.7rem 1rem;
  #|  border: 1px solid var(--border);
  #|  border-radius: 8px;
  #|  background: var(--code-bg);
  #|  font-family: ui-monospace, SFMono-Regular, Menlo, Monaco, Consolas, monospace;
  #|  font-size: 0.88rem;
  #|  overflow-x: auto;
  #|}
  #|.model-panel {
  #|  position: relative;
  #|  margin: 1rem 0 1.5rem;
  #|  min-height: 540px;
  #|  border: 1px solid var(--border);
  #|  border-radius: 10px;
  #|  overflow: hidden;
  #|  background: radial-gradient(circle at 50% 35%, rgba(100, 145, 210, 0.22), var(--bg) 72%);
  #|}
  #|.model-panel [hidden] { display: none !important; }
  #|.model-panel canvas { display: block; width: 100%; height: 540px; touch-action: none; }
  #|.model-panel:fullscreen, .model-panel:-webkit-full-screen {
  #|  width: 100vw; height: 100vh; margin: 0; border: 0; border-radius: 0;
  #|  background: radial-gradient(circle at 50% 35%, #1e293b, #0b0f17 75%);
  #|}
  #|.model-panel:fullscreen canvas, .model-panel:-webkit-full-screen canvas { width: 100vw; height: 100vh; }
  #|.model-panel .model-fallback { display: block; width: 100%; height: auto; }
  #|.model-hint {
  #|  position: absolute; left: 0.75rem; top: 0.75rem;
  #|  padding: 0.28rem 0.68rem; border: 1px solid var(--border); border-radius: 999px;
  #|  background: color-mix(in srgb, var(--bg) 88%, transparent);
  #|  backdrop-filter: blur(8px); -webkit-backdrop-filter: blur(8px);
  #|  color: var(--fg); font-size: 0.8rem; font-weight: 500; pointer-events: none; z-index: 5;
  #|}
  #|.viewer-toolbar {
  #|  position: absolute; top: 0.75rem; right: 0.75rem;
  #|  display: flex; flex-wrap: wrap; align-items: center; gap: 0.45rem;
  #|  padding: 0.4rem 0.55rem; border: 1px solid var(--border); border-radius: 10px;
  #|  background: color-mix(in srgb, var(--bg) 84%, transparent);
  #|  backdrop-filter: blur(8px); -webkit-backdrop-filter: blur(8px); z-index: 5;
  #|}
  #|.viewer-btn {
  #|  display: inline-flex; align-items: center; gap: 0.35rem;
  #|  padding: 0.32rem 0.68rem; border: 1px solid var(--border); border-radius: 7px;
  #|  background: color-mix(in srgb, var(--bg) 70%, var(--fg) 6%);
  #|  color: var(--fg); font: inherit; font-size: 0.82rem; font-weight: 550; cursor: pointer;
  #|}
  #|.viewer-btn:hover { border-color: var(--accent); background: color-mix(in srgb, var(--accent) 16%, var(--bg)); }
  #|.viewer-btn.is-active { border-color: var(--accent); background: color-mix(in srgb, var(--accent) 24%, var(--bg)); }
  #|.viewer-btn-primary { background: var(--accent); border-color: var(--accent); color: #fff; }
  #|.viewer-btn-primary:hover { background: color-mix(in srgb, var(--accent) 85%, #fff); border-color: var(--accent); }
  #|.viewer-slider-wrap { display: inline-flex; align-items: center; gap: 0.4rem; padding: 0 0.25rem; font-size: 0.8rem; color: var(--muted); }
  #|.viewer-slider { width: 110px; accent-color: var(--accent); cursor: pointer; }
  #|.viewer-slider-pct { min-width: 2.6em; text-align: right; font-variant-numeric: tabular-nums; }
  #|.viewer-part-tooltip {
  #|  position: absolute; right: 0.75rem; bottom: 0.65rem;
  #|  padding: 0.28rem 0.68rem; border: 1px solid var(--accent); border-radius: 999px;
  #|  background: color-mix(in srgb, var(--bg) 88%, transparent);
  #|  color: var(--fg); font-size: 0.8rem; font-weight: 550; pointer-events: none; z-index: 5;
  #|}
  #|.viewer-context-menu {
  #|  position: absolute; min-width: 210px; max-width: 320px; padding: 0.35rem;
  #|  border: 1px solid var(--border); border-radius: 9px;
  #|  background: color-mix(in srgb, var(--bg) 94%, #000 6%);
  #|  box-shadow: 0 10px 28px rgba(0, 0, 0, 0.42); z-index: 20;
  #|}
  #|.viewer-context-header {
  #|  padding: 0.3rem 0.55rem 0.4rem; margin-bottom: 0.25rem;
  #|  border-bottom: 1px solid var(--border); color: var(--muted); font-size: 0.76rem; font-weight: 600;
  #|}
  #|.viewer-context-item {
  #|  display: flex; align-items: center; gap: 0.45rem; width: 100%;
  #|  padding: 0.42rem 0.55rem; border: 0; border-radius: 6px;
  #|  background: transparent; color: var(--fg); font: inherit; font-size: 0.84rem; text-align: left; cursor: pointer;
  #|}
  #|.viewer-context-item:hover { background: color-mix(in srgb, var(--accent) 22%, transparent); }
  #|.viewer-focus-badge {
  #|  position: absolute; left: 0.75rem; top: 2.95rem;
  #|  display: inline-flex; align-items: center; gap: 0.45rem; max-width: 55%;
  #|  padding: 0.32rem 0.6rem 0.32rem 0.75rem; border: 1px solid var(--accent); border-radius: 999px;
  #|  background: color-mix(in srgb, var(--bg) 90%, var(--accent) 10%);
  #|  color: var(--fg); font-size: 0.8rem; font-weight: 600; z-index: 6;
  #|}
  #|.viewer-focus-clear {
  #|  border: 0; border-radius: 999px; padding: 0.1rem 0.45rem;
  #|  background: color-mix(in srgb, var(--accent) 22%, transparent); color: var(--fg); cursor: pointer;
  #|}
  #|.viewer-toast {
  #|  position: absolute; left: 50%; bottom: 0.75rem; transform: translateX(-50%);
  #|  padding: 0.35rem 0.85rem; border: 1px solid var(--accent); border-radius: 999px;
  #|  background: color-mix(in srgb, var(--bg) 92%, transparent);
  #|  color: var(--fg); font-size: 0.82rem; font-weight: 550; pointer-events: none; z-index: 25;
  #|}
  #|

///|
struct CatalogItem {
  kind : String
  cli_arg : String
  slug : String
  rel_url : String
  title : String
  desc : String
  cmd : String
  pkg_path : String
  src_path : String
}

///|
struct Card {
  kind : String
  slug : String
  tag : String
  title : String
  desc : String
  href : String
  thumb : String
  has_motion : Bool
}

///|
struct CliOptions {
  out_dir : String
  only : String
  skip_components : Bool
  style_only : Bool
  cache_from : String
  no_cache : Bool
  jobs : Int32
  repo_url : String
  show_help : Bool
}

///|
struct CmdResult {
  code : Int32
  stdout : String
  stderr : String
}

///|
struct BuildEnv {
  repo_root : String
  find_solidcraft : async () -> String?
  get_tool_versions : async () -> Map[String, String]
  run_cmd : async (String, Array[String], String?) -> CmdResult
}

///|
struct PendingWork {
  item : CatalogItem
  source_hash : String
  template_hash : String
  cached_entry : Map[String, String]
}

///|
struct WorkerResult {
  key : String
  card : Card
  entry : Map[String, String]
  tier : String
}

///|
fn item_key(item : CatalogItem) -> String {
  item.kind + "/" + item.slug
}

///|
fn make_card(
  item : CatalogItem,
  has_thumb : Bool,
  has_motion~ : Bool = false,
) -> Card {
  let thumb = if has_motion {
    item.rel_url + "motion-demo.gif"
  } else if has_thumb {
    item.rel_url + "preview.png"
  } else {
    ""
  }

  //
  {
    kind: item.kind,
    slug: item.slug,
    tag: item.kind + "/" + item.slug,
    title: item.title,
    desc: item.desc,
    href: item.rel_url,
    thumb,
    has_motion,
  }
}

///|
fn is_skip_dir(part : String) -> Bool {
  part == "_build" ||
  part == ".mooncakes" ||
  part == ".git" ||
  part == "__pycache__"
}

///|
fn path_has_skip_dir(path : String) -> Bool {
  for part in path.split("/") {
    if is_skip_dir(part.to_owned()) {
      return true
    }
  }
  false
}

///|
fn path_parent(path : String) -> String {
  let mut last_slash = -1
  let mut i = 0
  for ch in path {
    if ch == '/' {
      last_slash = i
    }
    i = i + 1
  }
  if last_slash < 0 {
    "."
  } else if last_slash == 0 {
    "/"
  } else {
    path.unsafe_substring(start=0, end=last_slash)
  }
}

///|
fn path_basename(path : String) -> String {
  let mut last_slash = -1
  let mut i = 0
  for ch in path {
    if ch == '/' {
      last_slash = i
    }
    i = i + 1
  }
  if last_slash >= 0 {
    path.unsafe_substring(start=last_slash + 1, end=path.length())
  } else {
    path
  }
}

///|
fn path_join(a : String, b : String) -> String {
  if b.has_prefix("/") {
    b
  } else if a == "" || a == "." {
    b
  } else if a.has_suffix("/") {
    a + b
  } else {
    a + "/" + b
  }
}

///|
fn strip_trailing_slash(p : String) -> String {
  let mut end = p.length()
  while end > 1 && p[end - 1] == '/' {
    end = end - 1
  }
  p.unsafe_substring(start=0, end~)
}

///|
fn rel_label(repo_root : String, path : String) -> String {
  let root = strip_trailing_slash(repo_root)
  let prefix = root + "/"
  if path.has_prefix(prefix) {
    path.unsafe_substring(start=prefix.length(), end=path.length())
  } else {
    path
  }
}

///|
fn html_escape(s : String) -> String {
  let sb = StringBuilder()
  for ch in s {
    match ch {
      '&' => sb.write_string("&amp;")
      '<' => sb.write_string("&lt;")
      '>' => sb.write_string("&gt;")
      '"' => sb.write_string("&quot;")
      '\'' => sb.write_string("&#x27;")
      _ => sb.write_char(ch)
    }
  }
  sb.to_string()
}

///|
fn format_inline_code(text : String) -> String {
  let sb = StringBuilder()
  let mut i = 0
  let n = text.length()
  while i < n {
    let ch = text[i]
    if ch == '`' {
      // Inline code: `...`
      let mut j = i + 1
      let mut found = -1
      while j < n {
        if text[j] == '`' {
          found = j
          break
        }
        j = j + 1
      }
      if found > i + 1 {
        sb.write_string("<code>")
        sb.write_string(
          html_escape(text.unsafe_substring(start=i + 1, end=found)),
        )
        sb.write_string("</code>")
        i = found + 1
        continue
      }
    } else if ch == '[' {
      // Markdown link: [label](url)
      let mut rb = i + 1
      let mut found_rb = -1
      while rb < n {
        if text[rb] == ']' {
          found_rb = rb
          break
        }
        rb = rb + 1
      }
      if found_rb > i + 1 && found_rb + 1 < n && text[found_rb + 1] == '(' {
        let mut rp = found_rb + 2
        let mut found_rp = -1
        while rp < n {
          if text[rp] == ')' {
            found_rp = rp
            break
          }
          rp = rp + 1
        }
        if found_rp > found_rb + 2 {
          let label = text.unsafe_substring(start=i + 1, end=found_rb)
          let url = text.unsafe_substring(start=found_rb + 2, end=found_rp)
          if url.has_prefix("http://") || url.has_prefix("https://") {
            sb.write_string("<a href=\"")
            sb.write_string(html_escape(url))
            sb.write_string("\" target=\"_blank\" rel=\"noopener\">")
            sb.write_string(html_escape(label))
            sb.write_string("</a>")
            i = found_rp + 1
            continue
          }
        }
      }
    } else if ch == '*' && i + 1 < n && text[i + 1] == '*' {
      // Bold: **...**
      let mut j = i + 2
      let mut found = -1
      while j + 1 < n {
        if text[j] == '*' && text[j + 1] == '*' {
          found = j
          break
        }
        j = j + 1
      }
      if found > i + 2 {
        sb.write_string("<strong>")
        sb.write_string(
          html_escape(text.unsafe_substring(start=i + 2, end=found)),
        )
        sb.write_string("</strong>")
        i = found + 2
        continue
      }
    } else if (ch == '_' || ch == '*') &&
      (i == 0 || text[i - 1] == ' ' || text[i - 1] == '(') {
      // Italic: _..._ or *...*
      let mut j = i + 1
      let mut found = -1
      while j < n {
        if text[j] == ch {
          found = j
          break
        }
        j = j + 1
      }
      if found > i + 1 {
        sb.write_string("<em>")
        sb.write_string(
          html_escape(text.unsafe_substring(start=i + 1, end=found)),
        )
        sb.write_string("</em>")
        i = found + 1
        continue
      }
    } else if ch == 'h' &&
      (
        text.unsafe_substring(start=i, end=n).has_prefix("https://") ||
        text.unsafe_substring(start=i, end=n).has_prefix("http://")
      ) {
      // Bare URL
      let mut j = i
      while j < n && text[j] != ' ' && text[j] != '\t' && text[j] != ')' {
        j = j + 1
      }
      let url = text.unsafe_substring(start=i, end=j)
      sb.write_string("<a href=\"")
      sb.write_string(html_escape(url))
      sb.write_string("\" target=\"_blank\" rel=\"noopener\">")
      sb.write_string(html_escape(url))
      sb.write_string("</a>")
      i = j
      continue
    }
    sb.write_string(html_escape(text.unsafe_substring(start=i, end=i + 1)))
    i = i + 1
  }
  sb.to_string()
}

///|
fn title_case_word(word : String) -> String {
  let lo = to_lower_ascii(word)
  match lo {
    "pvc" => "PVC"
    "imu" => "IMU"
    "cnc" => "CNC"
    "led" => "LED"
    "pip" => "PIP"
    "emt" => "EMT"
    "din" => "DIN"
    "din472" => "DIN 472"
    "iso" => "ISO"
    "nema" => "NEMA"
    "rev" => "REV"
    "duo" => "DUO"
    "cad" => "CAD"
    "step" => "STEP"
    "stl" => "STL"
    "3mf" => "3MF"
    "pcb" => "PCB"
    "bldc" => "BLDC"
    "vslot" => "V-Slot"
    "gobilda" => "goBILDA"
    "makerpipe" => "MakerPipe"
    "makerstore" => "MakerStore"
    "makerbeam" => "MakerBeam"
    "hiwin" => "HIWIN"
    _ => {
      let sb = StringBuilder()
      let mut first = true
      for ch in lo {
        if first && ch >= 'a' && ch <= 'z' {
          sb.write_char((ch.to_int() - 32).unsafe_to_char())
        } else {
          sb.write_char(ch)
        }
        first = false
      }
      sb.to_string()
    }
  }
}

///|
fn title_case(s : String) -> String {
  if to_lower_ascii(s) == "mot_edis" {
    return "MotEDis"
  }
  let words : Array[String] = Array()
  let cur = StringBuilder()
  for ch in s {
    if ch == '-' || ch == '_' || ch == ' ' {
      let w = cur.to_string()
      if w.length() > 0 {
        words.push(title_case_word(w))
        cur.reset()
      }
    } else {
      cur.write_char(ch)
    }
  }
  let last = cur.to_string()
  if last.length() > 0 {
    words.push(title_case_word(last))
  }
  join_strings(words, " ")
}

///|
fn to_lower_ascii(s : String) -> String {
  let sb = StringBuilder()
  for ch in s {
    if ch >= 'A' && ch <= 'Z' {
      sb.write_char((ch.to_int() + 32).unsafe_to_char())
    } else {
      sb.write_char(ch)
    }
  }
  sb.to_string()
}

///|
fn is_ascii_ws(b : Byte) -> Bool {
  b == b' ' || b == b'\t' || b == b'\r' || b == b'\n'
}

///|
fn bytes_line_trimmed_equals_data(
  raw : Bytes,
  start : Int32,
  end : Int32,
) -> Bool {
  let mut s = start
  let mut e = end
  while s < e && is_ascii_ws(raw[s]) {
    s = s + 1
  }
  while e > s && is_ascii_ws(raw[e - 1]) {
    e = e - 1
  }
  if e - s != 5 {
    return false
  }
  raw[s] == b'D' &&
  raw[s + 1] == b'A' &&
  raw[s + 2] == b'T' &&
  raw[s + 3] == b'A' &&
  raw[s + 4] == b';'
}

///|
fn hash_step_bytes(raw : Bytes) -> String {
  let n = raw.length()
  let mut pos = 0
  let mut data_start = -1
  while pos < n {
    let line_start = pos
    while pos < n && raw[pos] != b'\n' {
      pos = pos + 1
    }
    let line_end = if pos < n { pos + 1 } else { pos }
    if bytes_line_trimmed_equals_data(raw, line_start, line_end) {
      data_start = line_start
      break
    }
    pos = line_end
  }
  let digest = if data_start >= 0 {
    @crypto.sha256(raw[data_start:n])
  } else {
    @crypto.sha256(raw)
  }
  @crypto.bytes_to_hex_string(digest)
}

///|
async fn hash_step_data(path : String) -> String {
  let data = @fs.read_file(path) catch { _ => return "missing" }
  hash_step_bytes(data.binary())
}

///|
fn is_pkg_source_file(name : String) -> Bool {
  if name.has_prefix(".") || name == ".DS_Store" {
    return false
  }
  if name.has_suffix("_test.mbt") || name.has_suffix("_wbtest.mbt") {
    return false
  }
  if name.has_suffix(".md") || name == "pkg.generated.mbti" {
    return false
  }
  if name == "moon.pkg" || name == "moon.pkg.json" {
    return true
  }
  name.has_suffix(".mbt") ||
  name.has_suffix(".c") ||
  name.has_suffix(".h") ||
  name.has_suffix(".json") ||
  name.has_suffix(".py")
}

///|
fn is_ident_char(ch : Char) -> Bool {
  (ch >= 'a' && ch <= 'z') ||
  (ch >= 'A' && ch <= 'Z') ||
  (ch >= '0' && ch <= '9') ||
  ch == '_'
}

///|
fn is_ws_char(ch : Char) -> Bool {
  ch == ' ' || ch == '\t' || ch == '\r' || ch == '\n'
}

///|
fn strip_line_comments(s : String) -> String {
  let sb = StringBuilder()
  let n = s.length()
  let mut i = 0
  let mut in_str = false
  while i < n {
    let ch = s[i].unsafe_to_char()
    if in_str {
      sb.write_char(ch)
      if ch == '\\' && i + 1 < n {
        i = i + 1
        sb.write_char(s[i].unsafe_to_char())
      } else if ch == '"' {
        in_str = false
      }
      i = i + 1
    } else if ch == '"' {
      in_str = true
      sb.write_char(ch)
      i = i + 1
    } else if ch == '/' && i + 1 < n && s[i + 1] == '/' {
      i = i + 2
      while i < n && s[i] != '\n' {
        i = i + 1
      }
    } else {
      sb.write_char(ch)
      i = i + 1
    }
  }
  sb.to_string()
}

///|
fn parse_moon_pkg_imports_str(text : String) -> Array[String] {
  let imports : Array[String] = Array()
  let n = text.length()
  let mut i = 0
  while i < n {
    // Match keyword "import"
    if i + 6 <= n &&
      text.unsafe_substring(start=i, end=i + 6) == "import" &&
      (i == 0 || !is_ident_char(text[i - 1].unsafe_to_char())) &&
      (i + 6 == n || !is_ident_char(text[i + 6].unsafe_to_char())) {
      let mut j = i + 6
      while j < n && is_ws_char(text[j].unsafe_to_char()) {
        j = j + 1
      }
      if j < n && text[j] == '{' {
        let body_start = j + 1
        let mut k = body_start
        while k < n && text[k] != '}' {
          k = k + 1
        }
        if k < n && text[k] == '}' {
          let body = text.unsafe_substring(start=body_start, end=k)
          let mut m = k + 1
          while m < n && is_ws_char(text[m].unsafe_to_char()) {
            m = m + 1
          }
          let mut for_target = ""
          if m + 3 <= n &&
            text.unsafe_substring(start=m, end=m + 3) == "for" &&
            (m + 3 == n || !is_ident_char(text[m + 3].unsafe_to_char())) {
            let mut p = m + 3
            while p < n && is_ws_char(text[p].unsafe_to_char()) {
              p = p + 1
            }
            if p < n && text[p] == '"' {
              let q_start = p + 1
              let mut q = q_start
              while q < n && text[q] != '"' {
                q = q + 1
              }
              if q < n {
                for_target = text.unsafe_substring(start=q_start, end=q)
                m = q + 1
              }
            }
          }
          if for_target != "test" && for_target != "wbtest" {
            let cleaned = strip_line_comments(body)
            let cn = cleaned.length()
            let mut ci = 0
            while ci < cn {
              if cleaned[ci] == '"' {
                let s_start = ci + 1
                let mut cj = s_start
                while cj < cn && cleaned[cj] != '"' {
                  cj = cj + 1
                }
                if cj < cn {
                  imports.push(cleaned.unsafe_substring(start=s_start, end=cj))
                  ci = cj + 1
                } else {
                  break
                }
              } else {
                ci = ci + 1
              }
            }
          }
          i = m
          continue
        }
      }
    }
    i = i + 1
  }
  imports
}

///|
async fn parse_moon_pkg_imports(pkg_path : String) -> Array[String] {
  if !is_regular_file(pkg_path) {
    return Array()
  }
  let data = @fs.read_file(pkg_path) catch { _ => return Array() }
  let text = data.text() catch { _ => return Array() }
  parse_moon_pkg_imports_str(text)
}

///|
fn extract_quoted_field(line : String, key : String) -> String? {
  let trimmed = line.trim().to_owned()
  if !trimmed.has_prefix(key) {
    return None
  }
  let rest = trimmed
    .unsafe_substring(start=key.length(), end=trimmed.length())
    .trim_start()
    .to_owned()
  if !rest.has_prefix("=") {
    return None
  }
  let val = rest
    .unsafe_substring(start=1, end=rest.length())
    .trim_start()
    .to_owned()
  if !val.has_prefix("\"") {
    return None
  }
  let inner = val.unsafe_substring(start=1, end=val.length())
  match inner.find("\"") {
    Some(idx) => Some(inner.unsafe_substring(start=0, end=idx))
    None => None
  }
}

///|
async fn read_module_info(repo_root : String) -> (String, String) {
  let mod_path = path_join(repo_root, "moon.mod")
  let data = @fs.read_file(mod_path) catch {
    _ => return ("gmlewis/step", "0.0.0")
  }
  let text = data.text() catch { _ => return ("gmlewis/step", "0.0.0") }
  let mut name = "gmlewis/step"
  let mut version = "0.0.0"
  for line_view in text.split("\n") {
    let line = line_view.to_owned()
    match extract_quoted_field(line, "name") {
      Some(v) => name = v
      None => ()
    }
    match extract_quoted_field(line, "version") {
      Some(v) => version = v
      None => ()
    }
  }
  (name, version)
}

///|
async fn is_regular_file(path : String) -> Bool {
  if !(@fs.exists(path) catch { _ => false }) {
    return false
  }
  let k = @fs.kind(path) catch { _ => return false }
  k == @fs.FileKind::Regular
}

///|
async fn is_dir(path : String) -> Bool {
  if !(@fs.exists(path) catch { _ => false }) {
    return false
  }
  let k = @fs.kind(path) catch { _ => return false }
  k == @fs.FileKind::Directory
}

///|
async fn file_size_gt(path : String, min_bytes : Int64) -> Bool {
  if !is_regular_file(path) {
    return false
  }
  let sz = @fs.file_size(path) catch { _ => 0L }
  sz > min_bytes
}

///|
async fn resolve_path(p : String) -> String {
  let real = @fs.realpath(p) catch { _ => "" }
  if real != "" {
    real
  } else {
    p
  }
}

///|
async fn collect_item_source_files(
  repo_root : String,
  pkg_rel : String,
) -> Array[String] {
  let repo_root_res = resolve_path(repo_root)
  let (module_name, _) = read_module_info(repo_root_res)
  let start_dir = resolve_path(path_join(repo_root_res, pkg_rel))

  let queue : Array[String] = [start_dir]
  let cmd_dir = path_join(start_dir, "cmd")
  if is_regular_file(path_join(cmd_dir, "moon.pkg")) {
    queue.push(resolve_path(cmd_dir))
  }

  let visited : Map[String, Bool] = Map([])
  let collected : Map[String, Bool] = Map([])
  let mut head = 0
  while head < queue.length() {
    let pkg_dir = queue[head]
    head = head + 1
    if visited.contains(pkg_dir) || !is_dir(pkg_dir) {
      continue
    }
    if path_has_skip_dir(pkg_dir) {
      continue
    }
    visited[pkg_dir] = true

    let entries = @fs.readdir(pkg_dir, sort=true) catch { _ => [] }
    for name in entries {
      let child = path_join(pkg_dir, name)
      if is_regular_file(child) && is_pkg_source_file(name) {
        collected[resolve_path(child)] = true
      }
    }

    let imports = parse_moon_pkg_imports(path_join(pkg_dir, "moon.pkg"))
    let mod_prefix = module_name + "/"
    for imp in imports {
      let target : String? = if imp == module_name {
        Some(repo_root_res)
      } else if imp.has_prefix(mod_prefix) {
        let sub = imp.unsafe_substring(
          start=mod_prefix.length(),
          end=imp.length(),
        )
        let cand = resolve_path(path_join(repo_root_res, sub))
        if is_dir(cand) {
          Some(cand)
        } else {
          None
        }
      } else {
        None
      }
      match target {
        Some(t) => if !visited.contains(t) { queue.push(t) }
        None => ()
      }
    }
  }

  for
    rel in [
      "moon.mod", "run-example.sh", "scripts/csg_eval.py", "scripts/step_to_glb.py",
      "scripts/render-step/main.mbt",
    ] {
    let p = path_join(repo_root_res, rel)
    if is_regular_file(p) {
      collected[resolve_path(p)] = true
    }
  }

  let out : Array[String] = Array()
  for k, _ in collected {
    out.push(k)
  }
  out.sort_by((a, b) => a.lexical_compare(b))
  out
}

///|
fn update_hash_str(h : @crypto.SHA256, s : String) -> Unit {
  h.update(@utf8.encode(s))
}

///|
async fn hash_file_into(
  h : @crypto.SHA256,
  label : String,
  path : String,
) -> Unit {
  update_hash_str(h, label)
  h.update(b"\x00")
  let data = @fs.read_file(path) catch { _ => return }
  h.update(data.binary())
  h.update(b"\x00")
}

///|
fn sorted_map_keys(m : Map[String, String]) -> Array[String] {
  let keys : Array[String] = Array()
  for k, _ in m {
    keys.push(k)
  }
  keys.sort_by((a, b) => a.lexical_compare(b))
  keys
}

///|
async fn compute_source_hash(
  repo_root : String,
  item : CatalogItem,
  tool_versions : Map[String, String],
) -> String {
  let repo_root_res = resolve_path(repo_root)
  let h = @crypto.SHA256::new()
  let files = collect_item_source_files(repo_root_res, item.pkg_path)
  for p in files {
    hash_file_into(h, rel_label(repo_root_res, p), p)
  }
  for k in sorted_map_keys(tool_versions) {
    let v = tool_versions.get(k).unwrap_or("")
    update_hash_str(h, "tool:\{k}=\{v}\u{0}")
  }
  @crypto.bytes_to_hex_string(h.finalize())
}

///|
async fn compute_geometry_hash(
  repo_root : String,
  step_path : String,
  tool_versions : Map[String, String],
) -> String {
  let h = @crypto.SHA256::new()
  let step_hash = if is_regular_file(step_path) {
    hash_step_data(step_path)
  } else {
    "missing"
  }
  update_hash_str(h, "step_data:\{step_hash}\u{0}")
  let repo_root_res = resolve_path(repo_root)
  for rel in ["scripts/step_to_glb.py", "scripts/render-step/main.mbt"] {
    let p = path_join(repo_root_res, rel)
    if is_regular_file(p) {
      hash_file_into(h, rel, resolve_path(p))
    } else {
      update_hash_str(h, "\{rel}:none\u{0}")
    }
  }
  for k in sorted_map_keys(tool_versions) {
    let v = tool_versions.get(k).unwrap_or("")
    update_hash_str(h, "tool:\{k}=\{v}\u{0}")
  }
  @crypto.bytes_to_hex_string(h.finalize())
}

///|
async fn compute_template_hash(
  repo_root : String,
  item : CatalogItem,
  repo_url : String,
) -> String {
  let h = @crypto.SHA256::new()
  for
    pair in [
      ("scripts/viewer.js", path_join(repo_root, "scripts/viewer.js")),
      (
        "scripts/build_gh_pages.py",
        path_join(repo_root, "scripts/build_gh_pages.py"),
      ),
    ] {
    let (label, p) = pair
    if is_regular_file(p) {
      hash_file_into(h, label, p)
    } else {
      update_hash_str(h, "\{label}:none\u{0}")
    }
  }
  let mbt_self = path_join(repo_root, "scripts/build-gh-pages/main.mbt")
  if is_regular_file(mbt_self) {
    hash_file_into(h, "scripts/build-gh-pages/main.mbt", mbt_self)
  }
  update_hash_str(h, "item:title=\{item.title}\u{0}")
  update_hash_str(h, "item:desc=\{item.desc}\u{0}")
  update_hash_str(h, "item:cmd=\{item.cmd}\u{0}")
  update_hash_str(h, "item:src_path=\{item.src_path}\u{0}")
  update_hash_str(h, "repo_url:\{repo_url}\u{0}")
  @crypto.bytes_to_hex_string(h.finalize())
}

///|
fn json_escape(s : String) -> String {
  let sb = StringBuilder()
  for ch in s {
    match ch {
      '\\' => sb.write_string("\\\\")
      '"' => sb.write_string("\\\"")
      '\n' => sb.write_string("\\n")
      '\r' => sb.write_string("\\r")
      '\t' => sb.write_string("\\t")
      _ => sb.write_char(ch)
    }
  }
  sb.to_string()
}

///|
async fn load_manifest(cache_dir : String?) -> Map[String, Map[String, String]] {
  let empty : Map[String, Map[String, String]] = Map([])
  let dir = match cache_dir {
    Some(d) => d
    None => return empty
  }
  let mpath = path_join(dir, "manifest.json")
  if !is_regular_file(mpath) {
    return empty
  }
  let data = @fs.read_file(mpath) catch { _ => return empty }
  let text = data.text() catch { _ => return empty }
  let parsed = @json.parse(text) catch { _ => return empty }
  match parsed {
    Object(root_obj) => {
      match root_obj.get("schema") {
        Some(Number(n, ..)) => if n.to_int() != MANIFEST_SCHEMA { return empty }
        _ => return empty
      }
      match root_obj.get("items") {
        Some(Object(items_obj)) => {
          let out : Map[String, Map[String, String]] = Map([])
          for key, val in items_obj {
            match val {
              Object(entry_obj) => {
                let entry : Map[String, String] = Map([])
                for ek, ev in entry_obj {
                  match ev {
                    String(s) => entry[ek] = s
                    Number(n, ..) => entry[ek] = n.to_string()
                    True => entry[ek] = "true"
                    False => entry[ek] = "false"
                    Null => entry[ek] = ""
                    _ => ()
                  }
                }
                out[key] = entry
              }
              _ => ()
            }
          }
          out
        }
        _ => empty
      }
    }
    _ => empty
  }
}

///|
async fn save_manifest(
  site_dir : String,
  entries : Map[String, Map[String, String]],
) -> Unit {
  let sb = StringBuilder()
  sb.write_string("{\n  \"items\": {\n")
  let keys : Array[String] = Array()
  for k, _ in entries {
    keys.push(k)
  }
  keys.sort_by((a, b) => a.lexical_compare(b))
  for i in 0..<keys.length() {
    let key = keys[i]
    let entry = entries.get(key).unwrap_or(Map([]))
    sb.write_string("    \"\{json_escape(key)}\": {\n")
    let ekeys = sorted_map_keys(entry)
    for j in 0..<ekeys.length() {
      let ek = ekeys[j]
      let ev = entry.get(ek).unwrap_or("")
      let comma = if j + 1 < ekeys.length() { "," } else { "" }
      sb.write_string(
        "      \"\{json_escape(ek)}\": \"\{json_escape(ev)}\"\{comma}\n",
      )
    }
    let item_comma = if i + 1 < keys.length() { "," } else { "" }
    sb.write_string("    }\{item_comma}\n")
  }
  sb.write_string("  },\n  \"schema\": \{MANIFEST_SCHEMA}\n}\n")
  @fs.write_file(
    path_join(site_dir, "manifest.json"),
    sb.to_string(),
    create_mode=@fs.CreateOrTruncate,
  ) catch {
    _ => ()
  }
}

///|
fn join_strings(items : Array[String], sep : String) -> String {
  let sb = StringBuilder()
  for i in 0..<items.length() {
    if i > 0 {
      sb.write_string(sep)
    }
    sb.write_string(items[i])
  }
  sb.to_string()
}

///|
/// Converts a linked image badge `[![alt](img)](url)` into `[alt](url)`, or
/// returns `None` if `ln` is not a linked image badge.
fn extract_linked_image_badge(ln : String) -> String? {
  if !ln.has_prefix("[![") {
    return None
  }
  let inner = ln.unsafe_substring(start=3, end=ln.length())
  let alt_end = match inner.find("](") {
    Some(idx) => idx
    None => return None
  }
  let alt = inner.unsafe_substring(start=0, end=alt_end)
  let after_alt = inner.unsafe_substring(start=alt_end + 2, end=inner.length())
  let img_end = match after_alt.find(")](") {
    Some(idx) => idx
    None => return None
  }
  let after_img = after_alt.unsafe_substring(
    start=img_end + 3,
    end=after_alt.length(),
  )
  let url_end = match after_img.find(")") {
    Some(idx) => idx
    None => return None
  }
  let url = after_img.unsafe_substring(start=0, end=url_end)
  if alt != "" && url != "" {
    Some("[\{alt}](\{url})")
  } else {
    None
  }
}

///|
async fn extract_full_desc(
  ex_dir : String,
  slug : String,
  fallback : String,
) -> String {
  let readme = path_join(ex_dir, "README.md")
  if is_regular_file(readme) {
    let data = @fs.read_file(readme) catch { _ => return fallback }
    let text = data.text() catch { _ => return fallback }
    let paragraphs : Array[String] = Array()
    let cur : Array[String] = Array()
    let mut saw_heading = false
    for raw in text.split("\n") {
      let ln = raw.trim().to_owned()
      if ln == "" {
        if cur.length() > 0 {
          paragraphs.push(join_strings(cur, " "))
          cur.clear()
        }
        continue
      }
      if ln.has_prefix("===") || ln.has_prefix("---") || ln.has_prefix("```") {
        break
      }
      if ln.has_prefix("#") {
        if saw_heading || paragraphs.length() > 0 || cur.length() > 0 {
          break
        }
        saw_heading = true
        continue
      }
      if ln.has_prefix("|") || ln.has_prefix("![") {
        if cur.length() > 0 {
          paragraphs.push(join_strings(cur, " "))
          cur.clear()
        }
        continue
      }
      match extract_linked_image_badge(ln) {
        Some(link_md) => {
          cur.push(link_md)
          continue
        }
        None => ()
      }
      cur.push(ln)
    }
    if cur.length() > 0 {
      paragraphs.push(join_strings(cur, " "))
    }
    if paragraphs.length() > 0 {
      return join_strings(paragraphs, " ")
    }
  }

  let mbt_files : Array[String] = Array()
  let main_mbt = path_join(ex_dir, "main.mbt")
  if is_regular_file(main_mbt) {
    mbt_files.push(main_mbt)
  } else {
    let entries = @fs.readdir(ex_dir, sort=true) catch { _ => [] }
    for name in entries {
      if name.has_suffix(".mbt") && !name.has_suffix("_test.mbt") {
        mbt_files.push(path_join(ex_dir, name))
      }
    }
  }
  for mbt in mbt_files {
    let data = @fs.read_file(mbt) catch { _ => continue }
    let text = data.text() catch { _ => continue }
    let para : Array[String] = Array()
    let mut line_no = 0
    for raw in text.split("\n") {
      if line_no >= 40 {
        break
      }
      line_no = line_no + 1
      let s = raw.trim().to_owned()
      if s.has_prefix("///|") {
        if para.length() > 0 {
          break
        }
        continue
      }
      if s.has_prefix("///") {
        let body = s.unsafe_substring(start=3, end=s.length()).trim().to_owned()
        if body == "" {
          if para.length() > 0 {
            break
          }
          continue
        }
        if para.length() == 0 &&
          (body == slug || body.has_prefix(slug + " ") || body.has_prefix("#")) {
          continue
        }
        para.push(body)
      } else if para.length() > 0 {
        break
      }
    }
    if para.length() > 0 {
      return join_strings(para, " ")
    }
  }
  fallback
}

///|
fn is_all_digits(s : String) -> Bool {
  if s.length() == 0 {
    return false
  }
  for ch in s {
    if ch < '0' || ch > '9' {
      return false
    }
  }
  true
}

///|
fn split_first_token(s : String) -> (String, String) {
  let trimmed = s.trim_start().to_owned()
  let n = trimmed.length()
  let mut i = 0
  while i < n && !is_ws_char(trimmed[i].unsafe_to_char()) {
    i = i + 1
  }
  let tok = trimmed.unsafe_substring(start=0, end=i)
  let rest = trimmed.unsafe_substring(start=i, end=n).trim_start().to_owned()
  (tok, rest)
}

///|
async fn parse_list_output(
  repo_root : String,
  stdout : String,
  include_components : Bool,
) -> Array[CatalogItem] {
  let items : Array[CatalogItem] = Array()
  let mut section = ""
  for line_view in stdout.split("\n") {
    let line = line_view.to_owned()
    if line.has_prefix("Examples (") {
      section = "examples"
      continue
    }
    if line.has_prefix("Component examples (") {
      section = "components"
      continue
    }
    if !line.has_prefix("  ") {
      continue
    }
    if section == "examples" {
      let (num, rest1) = split_first_token(line)
      let (name, rest2) = split_first_token(rest1)
      let desc = rest2.trim().to_owned()
      if is_all_digits(num) && name != "" {
        let dir_name = "\{num}-\{name}"
        let full_desc = extract_full_desc(
          path_join(repo_root, "examples/" + dir_name),
          dir_name,
          desc,
        )
        items.push({
          kind: "examples",
          cli_arg: dir_name,
          slug: dir_name,
          rel_url: "examples/\{dir_name}/",
          title: title_case(name),
          desc: full_desc,
          cmd: "./run-example.sh \{num} --view",
          pkg_path: "examples/\{dir_name}",
          src_path: "examples/\{dir_name}",
        })
      }
    } else if section == "components" && include_components {
      let (name, rest1) = split_first_token(line)
      let desc = rest1.trim().to_owned()
      if name != "" {
        let comp_dir = path_join(repo_root, "components/examples/" + name)
        let src_path = if is_dir(comp_dir) {
          "components/examples/\{name}"
        } else {
          "components"
        }
        items.push({
          kind: "components",
          cli_arg: "components/\{name}",
          slug: name,
          rel_url: "components/\{name}/",
          title: title_case(name),
          desc,
          cmd: "./run-example.sh \{name} --view",
          pkg_path: "components/examples/\{name}",
          src_path,
        })
      }
    }
  }
  items
}

///|
async fn copy_file(src : String, dst : String) -> Unit {
  let data = @fs.read_file(src) catch { _ => return }
  @fs.write_file(dst, data.binary(), create_mode=@fs.CreateOrTruncate) catch {
    _ => ()
  }
}

///|
async fn copy_tree(src : String, dst : String) -> Unit {
  @fs.mkdir(dst, recursive=true, allow_exist=true) catch {
    _ => ()
  }
  let entries = @fs.readdir(src, sort=true) catch { _ => return }
  for name in entries {
    let s = path_join(src, name)
    let d = path_join(dst, name)
    if is_dir(s) {
      copy_tree(s, d)
    } else if is_regular_file(s) {
      copy_file(s, d)
    }
  }
}

///|
async fn precompile_moonbit(env : BuildEnv, pkg_paths : Array[String]) -> Bool {
  let seen : Map[String, Bool] = Map([])
  let targets : Array[String] = Array()
  for p in pkg_paths {
    if !seen.contains(p) {
      seen[p] = true
      targets.push(p)
    }
  }
  targets.sort_by((a, b) => a.lexical_compare(b))
  if targets.length() == 0 {
    return true
  }
  let cmd_args : Array[String] = ["build"]
  for t in targets {
    cmd_args.push(t)
  }
  println("==> Pre-compiling MoonBit targets (\{targets.length()}) ...")
  let res = (env.run_cmd)("moon", cmd_args, Some(env.repo_root))
  res.code == 0
}

///|
async fn item_supports_motions(repo_root : String, item : CatalogItem) -> Bool {
  let dir = path_join(repo_root, item.pkg_path)
  let entries = @fs.readdir(dir, sort=true) catch { _ => return false }
  for name in entries {
    if name.has_suffix(".mbt") {
      let path = path_join(dir, name)
      if is_regular_file(path) {
        let data = @fs.read_file(path) catch { _ => continue }
        let text = data.text() catch { _ => continue }
        if text.contains("handle_motion_output") {
          return true
        }
      }
    }
  }
  false
}

///|
async fn generate_step(
  env : BuildEnv,
  item : CatalogItem,
  step_out : String,
) -> Bool {
  let supports_motions = item_supports_motions(env.repo_root, item)
  let motions_path = path_join(path_parent(step_out), "motions.json")
  let variants : Array[Array[String]] = [["--detail", "detailed"], []]
  for extra in variants {
    if supports_motions {
      @fs.remove(motions_path, allow_missing=true) catch {
        _ => ()
      }
    }
    let args : Array[String] = [item.cli_arg, "--headless", "--eval", step_out]
    if supports_motions {
      args.push("--motions")
      args.push(motions_path)
    }
    for e in extra {
      args.push(e)
    }
    let res = (env.run_cmd)("./run-example.sh", args, Some(env.repo_root))
    if res.code == 0 && file_size_gt(step_out, 100L) {
      return true
    }
  }
  @cli.eprintln("warning: failed to generate STEP for \{item.cli_arg}")
  false
}

///|
async fn render_iso_png(
  env : BuildEnv,
  sc : String?,
  step_path : String,
  png_path : String,
) -> Bool {
  let parent = path_parent(png_path)
  let base = path_basename(png_path)
  let tmp_name = match base.rev_find(".") {
    Some(idx) =>
      base.unsafe_substring(start=0, end=idx) +
      ".tmp" +
      base.unsafe_substring(start=idx, end=base.length())
    None => base + ".tmp"
  }
  let tmp_png = path_join(parent, tmp_name)

  let mut ok = false
  match sc {
    Some(sc_bin) => {
      let abs_step = resolve_path(step_path)
      let abs_tmp = path_join(resolve_path(parent), tmp_name)
      let res = (env.run_cmd)(
        sc_bin,
        [
          "snapshot", "--in", abs_step, "--out", abs_tmp, "--view", "iso", "--no-grid",
          "--no-axes", "--width", "800", "--height", "600",
        ],
        None,
      )
      if res.code == 0 && file_size_gt(tmp_png, 100L) {
        @fs.rename(tmp_png, png_path, replace=true) catch {
          _ => ()
        }
        ok = true
      } else {
        @fs.remove(tmp_png, allow_missing=true) catch {
          _ => ()
        }
      }
    }
    None => ()
  }

  if !ok {
    // Fallback to scripts/render-step
    let res = (env.run_cmd)(
      "moon",
      ["run", "scripts/render-step", "--", step_path, tmp_png],
      Some(env.repo_root),
    )
    if res.code == 0 && file_size_gt(tmp_png, 100L) {
      @fs.rename(tmp_png, png_path, replace=true) catch {
        _ => ()
      }
      ok = true
    }
  }

  @fs.remove(tmp_png, allow_missing=true) catch {
    _ => ()
  }
  ok
}

///|
fn exploded_extra_args(item : CatalogItem) -> Array[String]? {
  if (
      item.kind == "components" &&
      (item.slug == "wolfrom" || item.slug == "stepped")
    ) ||
    (item.kind == "examples" && item.slug == "39-axial-snap-fit") {
    Some(["--part", "exploded"])
  } else if item.kind == "examples" && item.slug == "40-split-ring-planetary" {
    Some(["--mode", "exploded"])
  } else {
    None
  }
}

///|
async fn generate_exploded_step(
  env : BuildEnv,
  item : CatalogItem,
  extra_args : Array[String],
  step_out : String,
) -> Bool {
  let args : Array[String] = [item.cli_arg, "--headless", "--eval", step_out]
  for e in extra_args {
    args.push(e)
  }
  let res = (env.run_cmd)("./run-example.sh", args, Some(env.repo_root))
  res.code == 0 && file_size_gt(step_out, 100L)
}

///|
async fn run_step_to_glb(
  env : BuildEnv,
  step_path : String,
  glb_path : String,
  exploded_step~ : String? = None,
  explode_json~ : String? = None,
) -> CmdResult {
  let script = path_join(env.repo_root, "scripts/step_to_glb.py")
  let args : Array[String] = [step_path, "-o", glb_path]
  match (exploded_step, explode_json) {
    (Some(exp), Some(ej)) => {
      args.push("--exploded")
      args.push(exp)
      args.push("--explode-json")
      args.push(ej)
    }
    _ => ()
  }
  (env.run_cmd)(script, args, Some(env.repo_root))
}

///|
async fn convert_and_render_concurrently(
  env : BuildEnv,
  sc : String?,
  step_path : String,
  glb_path : String,
  png_path : String,
  exploded_step~ : String? = None,
  explode_json~ : String? = None,
) -> (CmdResult, Bool) {
  @async.with_task_group(group => {
    let glb_task = group.spawn(() => {
      run_step_to_glb(env, step_path, glb_path, exploded_step~, explode_json~)
    })
    let png_task = group.spawn(() => {
      render_iso_png(env, sc, step_path, png_path)
    })
    let glb_res = glb_task.wait()
    let has_thumb = png_task.wait()
    (glb_res, has_thumb)
  }) catch {
    _ => ({ code: 1, stdout: "", stderr: "concurrent task failed", }, false)
  }
}

///|
async fn render_detail_page(
  repo_root : String,
  item : CatalogItem,
  out_dir : String,
  repo_url : String,
  has_thumb : Bool,
) -> Unit {
  copy_file(
    path_join(repo_root, "scripts/viewer.js"),
    path_join(out_dir, "viewer.js"),
  )
  let fallback_img = if has_thumb {
    "<img class=\"model-fallback\" src=\"preview.png\" alt=\"\{html_escape(item.title)}\">"
  } else {
    ""
  }
  let doc =
    $|<!DOCTYPE html>
    $|<html lang="en">
    $|<head>
    $|  <meta charset="utf-8">
    $|  <meta name="viewport" content="width=device-width, initial-scale=1">
    $|  <title>\{html_escape(item.slug)} — \{html_escape(item.title)}</title>
    $|  <style>\{DETAIL_PAGE_CSS}</style>
    $|</head>
    $|<body>
    $|  <nav class="gh-pages-nav">
    $|    <a id="back-to-catalog" href="../../">← All Examples</a>
    $|    <a href="\{html_escape(repo_url)}/tree/master/\{html_escape(item.src_path)}" target="_blank" rel="noopener">View Source on GitHub ↗</a>
    $|  </nav>
    $|  <script>
    $|    (() => {
    $|      const a = document.getElementById("back-to-catalog");
    $|      if (!a) return;
    $|      const normUrl = (u) => {
    $|        const p = new URL(u, location.href);
    $|        const path = p.pathname.endsWith("/index.html") ? p.pathname.slice(0, -10) : p.pathname;
    $|        return p.origin + path;
    $|      };
    $|      a.addEventListener("click", (ev) => {
    $|        if (ev.metaKey || ev.ctrlKey || ev.shiftKey || ev.altKey || ev.button !== 0) return;
    $|        try {
    $|          const target = normUrl(a.getAttribute("href"));
    $|          if (history.length > 1 && document.referrer && normUrl(document.referrer) === target) {
    $|            ev.preventDefault();
    $|            history.back();
    $|          }
    $|        } catch (_) {}
    $|      });
    $|    })();
    $|  </script>
    $|  <h1>\{html_escape(item.title)}</h1>
    $|  <p class="desc">\{format_inline_code(item.desc)}</p>
    $|  <pre class="cmd">\{html_escape(item.cmd)}</pre>
    $|  <div class="model-panel" id="model-panel">
    $|    \{fallback_img}
    $|    <canvas hidden aria-label="Interactive 3D model view"></canvas>
    $|    <div class="model-hint" hidden></div>
    $|  </div>
    $|  <script type="importmap">{"imports":{"three":"https://cdn.jsdelivr.net/npm/three@0.170.0/build/three.module.js","three/addons/":"https://cdn.jsdelivr.net/npm/three@0.170.0/examples/jsm/"}}</script>
    $|  <script type="module" src="viewer.js"></script>
    $|</body>
    $|</html>
    $|
  @fs.write_file(
    path_join(out_dir, "index.html"),
    doc,
    create_mode=@fs.CreateOrTruncate,
  ) catch {
    _ => ()
  }
}

///|
fn render_cards_html(subset : Array[Card]) -> String {
  let parts : Array[String] = Array()
  for c in subset {
    let thumb = if c.thumb != "" {
      "<img src=\"\{html_escape(c.thumb)}\" alt=\"\{html_escape(c.title)}\" loading=\"lazy\">"
    } else {
      "<span class=\"thumb-placeholder\">Interactive 3D Model</span>"
    }
    let badge = if c.has_motion {
      "<span class=\"thumb-badge\">3D Motion</span>"
    } else {
      ""
    }
    let search_text = html_escape(
      to_lower_ascii("\{c.slug} \{c.title} \{c.desc}"),
    )
    let card_html =
      $|<a class="card" href="\{html_escape(c.href)}" data-search="\{search_text}">
      $|  <div class="thumb-wrap">\{thumb}\{badge}</div>
      $|  <div class="card-body">
      $|    <div class="card-tag">\{html_escape(c.tag)}</div>
      $|    <h3 class="card-title">\{html_escape(c.title)}</h3>
      $|    <p class="card-desc">\{html_escape(c.desc)}</p>
      $|  </div>
      $|</a>
    parts.push(card_html)
  }
  join_strings(parts, "\n")
}

///|
async fn write_catalog_index(
  site_dir : String,
  module_name : String,
  version : String,
  repo_url : String,
  cards : Array[Card],
) -> Unit {
  let ex_cards = cards.filter(c => c.kind == "examples")
  let comp_cards = cards.filter(c => c.kind == "components")
  let sections = StringBuilder()
  if ex_cards.length() > 0 {
    sections.write_string(
      "<h2 class=\"section-heading\">Examples (\{ex_cards.length()})</h2>\n<div class=\"grid\">\{render_cards_html(ex_cards)}</div>",
    )
  }
  if comp_cards.length() > 0 {
    sections.write_string(
      "<h2 class=\"section-heading\">Component Library (\{comp_cards.length()})</h2>\n<div class=\"grid\">\{render_cards_html(comp_cards)}</div>",
    )
  }
  let doc =
    $|<!DOCTYPE html>
    $|<html lang="en">
    $|<head>
    $|  <meta charset="utf-8">
    $|  <meta name="viewport" content="width=device-width, initial-scale=1">
    $|  <title>\{html_escape(module_name)} — Interactive STEP Catalog</title>
    $|  <style>\{CATALOG_CSS}</style>
    $|</head>
    $|<body>
    $|  <header class="hero">
    $|    <div class="hero-top">
    $|      <h1>\{html_escape(module_name)}</h1>
    $|      <div class="hero-links">
    $|        <span class="pill">v\{html_escape(version)}</span>
    $|        <a class="pill" href="\{html_escape(repo_url)}" target="_blank" rel="noopener">GitHub Repo ↗</a>
    $|      </div>
    $|    </div>
    $|    <p class="subtitle">
    $|      Interactive 3D STEP geometry catalog generated from MoonBit source code.
    $|      Click any card below to inspect the detailed 3D model in full screen.
    $|    </p>
    $|    <input type="search" id="filter" class="search-bar" placeholder="Filter \{cards.length()} examples & components…" aria-label="Filter examples">
    $|  </header>
    $|  <main id="catalog-main">
    $|    \{sections.to_string()}
    $|  </main>
    $|  <footer>
    $|    <span>Generated locally by <code>./publish-gh-pages.sh</code> (\{cards.length()} models)</span>
    $|    <a href="\{html_escape(repo_url)}" target="_blank" rel="noopener">\{html_escape(repo_url)}</a>
    $|  </footer>
    $|  <script>
    $|    try { if ("scrollRestoration" in history) history.scrollRestoration = "manual"; } catch (_) {}
    $|    const input = document.getElementById("filter");
    $|    const catalogMain = document.getElementById("catalog-main");
    $|    const cards = Array.from(document.querySelectorAll("#catalog-main .card"));
    $|    const SCROLL_KEY = "moonbit-step-catalog-scroll";
    $|    const FILTER_KEY = "moonbit-step-catalog-filter";
    $|    let restored = false;
    $|    let scrollTimer = null;
    $|    function applyFilter() {
    $|      const q = input.value.trim().toLowerCase();
    $|      for (const c of cards) {
    $|        const hay = c.getAttribute("data-search") || "";
    $|        c.style.display = !q || hay.includes(q) ? "" : "none";
    $|      }
    $|    }
    $|    function saveState() {
    $|      try {
    $|        sessionStorage.setItem(SCROLL_KEY, String(window.scrollY || 0));
    $|        sessionStorage.setItem(FILTER_KEY, input.value || "");
    $|      } catch (_) {}
    $|    }
    $|    function restoreState() {
    $|      restored = false;
    $|      try {
    $|        const savedFilter = sessionStorage.getItem(FILTER_KEY);
    $|        if (savedFilter !== null && input.value !== savedFilter) {
    $|          input.value = savedFilter;
    $|          applyFilter();
    $|        }
    $|        const savedY = sessionStorage.getItem(SCROLL_KEY);
    $|        if (savedY !== null) {
    $|          const y = Number(savedY);
    $|          if (!Number.isNaN(y) && y > 0) {
    $|            window.scrollTo(0, y);
    $|            requestAnimationFrame(() => {
    $|              window.scrollTo(0, y);
    $|              requestAnimationFrame(() => {
    $|                window.scrollTo(0, y);
    $|                restored = true;
    $|              });
    $|            });
    $|            return;
    $|          }
    $|        }
    $|      } catch (_) {}
    $|      restored = true;
    $|    }
    $|    input.addEventListener("input", () => {
    $|      applyFilter();
    $|      saveState();
    $|    });
    $|    window.addEventListener("scroll", () => {
    $|      if (!restored) return;
    $|      if (scrollTimer) clearTimeout(scrollTimer);
    $|      scrollTimer = setTimeout(saveState, 100);
    $|    }, { passive: true });
    $|    if (catalogMain) {
    $|      catalogMain.addEventListener("click", (ev) => {
    $|        if (ev.target && ev.target.closest && ev.target.closest("a.card")) {
    $|          saveState();
    $|        }
    $|      });
    $|    }
    $|    window.addEventListener("pagehide", () => {
    $|      if (restored) saveState();
    $|    });
    $|    window.addEventListener("pageshow", restoreState);
    $|    restoreState();
    $|  </script>
    $|</body>
    $|</html>
    $|
  @fs.write_file(
    path_join(site_dir, "index.html"),
    doc,
    create_mode=@fs.CreateOrTruncate,
  ) catch {
    _ => ()
  }
  @fs.write_file(
    path_join(site_dir, ".nojekyll"),
    "",
    create_mode=@fs.CreateOrTruncate,
  ) catch {
    _ => ()
  }
}

///|
async fn same_file_contents(a : String, b : String) -> Bool {
  if !is_regular_file(a) || !is_regular_file(b) {
    return false
  }
  let da = @fs.read_file(a) catch { _ => return false }
  let db = @fs.read_file(b) catch { _ => return false }
  let ba = da.binary()
  let bb = db.binary()
  if ba.length() != bb.length() {
    return false
  }
  for i in 0..<ba.length() {
    if ba[i] != bb[i] {
      return false
    }
  }
  true
}

///|
/// Removes motion assets left in `page_dir` by an earlier build when the item
/// package no longer provides a motion clip.
async fn clear_stale_motions(
  repo_root : String,
  item : CatalogItem,
  page_dir : String,
) -> Unit {
  if item_supports_motions(repo_root, item) {
    return
  }
  @fs.remove(path_join(page_dir, "motions.json"), allow_missing=true) catch {
    _ => ()
  }
  @fs.remove(path_join(page_dir, "motion-demo.gif"), allow_missing=true) catch {
    _ => ()
  }
}

///|
async fn copy_motions_if_present(
  repo_root : String,
  item : CatalogItem,
  work_dir : String,
  page_dir : String,
) -> Unit {
  let candidates = [
    path_join(work_dir, "motions.json"),
    path_join(path_parent(item.src_path), "motions.json"),
    path_join(
      path_join(path_join(repo_root, "build"), item.slug),
      "motions.json",
    ),
  ]
  let dst = path_join(page_dir, "motions.json")
  for src in candidates {
    if is_regular_file(src) && resolve_path(src) != resolve_path(dst) {
      if !same_file_contents(src, dst) {
        copy_file(src, dst)
        @fs.remove(path_join(page_dir, "motion-demo.gif"), allow_missing=true) catch {
          _ => ()
        }
      }
      return
    }
  }
}

///|
fn bytes_contains_ascii(
  haystack : Bytes,
  start : Int32,
  end : Int32,
  needle : Bytes,
) -> Bool {
  let nlen = needle.length()
  if nlen == 0 {
    return true
  }
  if end - start < nlen {
    return false
  }

  //
  let limit = end - nlen
  for i in start..<=limit {
    let mut matched = true
    for j in 0..<nlen {
      if haystack[i + j] != needle[j] {
        matched = false
        break
      }
    }
    if matched {
      return true
    }
  }
  false
}

///|
async fn glb_uses_draco(path : String) -> Bool {
  let data = @fs.read_file(path) catch { _ => return false }
  let raw = data.binary()
  if raw.length() < 20 {
    return false
  }
  if raw[0] != b'g' || raw[1] != b'l' || raw[2] != b'T' || raw[3] != b'F' {
    return false
  }

  //
  let chunk_len = raw[12].to_int() |
    (raw[13].to_int() << 8) |
    (raw[14].to_int() << 16) |
    (raw[15].to_int() << 24)
  if chunk_len <= 0 || 20 + chunk_len > raw.length() {
    return false
  }

  //
  bytes_contains_ascii(raw, 20, 20 + chunk_len, b"KHR_draco_mesh_compression")
}

///|
async fn ensure_motion_gif(
  env : BuildEnv,
  page_dir : String,
  cached_page_dir : String?,
  no_cache : Bool,
) -> Bool {
  let gif_path = path_join(page_dir, "motion-demo.gif")
  if file_size_gt(gif_path, 100L) {
    return true
  }

  //
  // Only generate when motions.json is present in page_dir.
  let motions_path = path_join(page_dir, "motions.json")
  if !is_regular_file(motions_path) {
    return false
  }

  //
  // Reuse cached motion-demo.gif when caching is enabled and motions.json
  // is unchanged from the cached page.
  if !no_cache {
    match cached_page_dir {
      Some(cpd) => {
        let cached_motions = path_join(cpd, "motions.json")
        let cached_gif = path_join(cpd, "motion-demo.gif")
        if file_size_gt(cached_gif, 100L) &&
          same_file_contents(motions_path, cached_motions) {
          if resolve_path(cached_gif) != resolve_path(gif_path) {
            copy_file(cached_gif, gif_path)
          }
          if file_size_gt(gif_path, 100L) {
            return true
          }
        }
      }
      None => ()
    }
  }

  //
  // Locate glTF / GLB input and motion-gif runner script.
  let gltf_cand = path_join(page_dir, "assembly.gltf")
  let glb_cand = path_join(page_dir, "assembly.glb")
  let runner = path_join(env.repo_root, "tools/motion-gif/run.sh")
  if !is_regular_file(runner) {
    @cli.eprintln(
      "warning: tools/motion-gif/run.sh not found; skipping motion-demo.gif for \{page_dir}",
    )
    return false
  }

  //
  // Decompress Draco-compressed GLB into a temp file when needed.
  let mut tmp_dir = ""
  let gltf_input = if is_regular_file(gltf_cand) {
    gltf_cand
  } else if is_regular_file(glb_cand) {
    if glb_uses_draco(glb_cand) {
      let td = @fs.tmpdir(prefix="gh-pages-motion-gif-") catch {
        _ => {
          @cli.eprintln(
            "warning: failed to create tmpdir for Draco decompression in \{page_dir}",
          )
          return false
        }
      }
      tmp_dir = td
      let tmp_glb = path_join(td, "uncompressed.glb")
      let decomp = (env.run_cmd)(
        "npx",
        ["--yes", "@gltf-transform/cli", "copy", glb_cand, tmp_glb],
        Some(env.repo_root),
      )
      if decomp.code != 0 || !file_size_gt(tmp_glb, 100L) {
        @fs.rmdir(td, recursive=true, allow_missing=true) catch {
          _ => ()
        }
        let err_txt = decomp.stderr.trim().to_owned()
        @cli.eprintln(
          "warning: Draco decompression failed for \{page_dir} (skipping motion-demo.gif): \{err_txt}",
        )
        return false
      }
      tmp_glb
    } else {
      glb_cand
    }
  } else {
    return false
  }

  //
  // Invoke tools/motion-gif/run.sh (non-fatal on failure so CI stays resilient).
  let args : Array[String] = ["--gltf", gltf_input, "--motions", motions_path]
  let explode_path = path_join(page_dir, "explode.json")
  if is_regular_file(explode_path) {
    args.push("--explode")
    args.push(explode_path)
  }
  args.push("--out")
  args.push(gif_path)

  //
  let res = (env.run_cmd)(runner, args, Some(env.repo_root))
  if tmp_dir != "" {
    @fs.rmdir(tmp_dir, recursive=true, allow_missing=true) catch {
      _ => ()
    }
  }
  if res.code != 0 || !file_size_gt(gif_path, 100L) {
    @fs.remove(gif_path, allow_missing=true) catch {
      _ => ()
    }
    let err_txt = res.stderr.trim().to_owned()
    @cli.eprintln(
      "warning: motion-gif failed for \{page_dir} (non-fatal): \{err_txt}",
    )
    return false
  }
  true
}

///|
async fn process_item_worker(
  env : BuildEnv,
  work : PendingWork,
  site_dir : String,
  cache_dir : String?,
  tool_versions : Map[String, String],
  sc : String?,
  repo_url : String,
  no_cache : Bool,
) -> WorkerResult? {
  let item = work.item
  let key = item_key(item)
  let page_dir = path_join(path_join(site_dir, item.kind), item.slug)
  let cached_page_dir : String? = match cache_dir {
    Some(cd) => Some(path_join(path_join(cd, item.kind), item.slug))
    None => None
  }
  let cached_geom_hash = work.cached_entry.get("geometry_hash").unwrap_or("")
  let wants_explode = exploded_extra_args(item) is Some(_)
  let has_cached_geom = match cached_page_dir {
    Some(cpd) =>
      !no_cache &&
      is_regular_file(path_join(cpd, "assembly.glb")) &&
      (!wants_explode || is_regular_file(path_join(cpd, "explode.json"))) &&
      cached_geom_hash != ""
    None => false
  }

  let td = @fs.tmpdir(prefix="gh-pages-step-\{item.slug}-") catch {
    _ => return None
  }
  let tmp_step = path_join(td, "\{item.slug}.step")
  let tmp_exploded_path = path_join(td, "\{item.slug}-exploded.step")

  let mut result : WorkerResult? = None
  if has_cached_geom {
    match cached_page_dir {
      Some(cpd) => {
        println("==> [Tier 2 check] Generating STEP for \{key} ...")
        if generate_step(env, item, tmp_step) {
          let geometry_hash = compute_geometry_hash(
            env.repo_root,
            tmp_step,
            tool_versions,
          )
          if geometry_hash == cached_geom_hash {
            println(
              "==> [Tier 2 HIT] Geometry unchanged for \{key}; reusing cached GLB & preview",
            )
            @fs.mkdir(page_dir, recursive=true, allow_exist=true) catch {
              _ => ()
            }
            for
              fname in [
                "assembly.glb", "preview.png", "explode.json", "motions.json", "motion-demo.gif",
              ] {
              let src = path_join(cpd, fname)
              let dst = path_join(page_dir, fname)
              if is_regular_file(src) && resolve_path(src) != resolve_path(dst) {
                copy_file(src, dst)
              }
            }
            let fresh_motions = path_join(td, "motions.json")
            if is_regular_file(fresh_motions) {
              let cached_motions = path_join(cpd, "motions.json")
              if !same_file_contents(fresh_motions, cached_motions) {
                copy_file(fresh_motions, path_join(page_dir, "motions.json"))
                @fs.remove(
                  path_join(page_dir, "motion-demo.gif"),
                  allow_missing=true,
                ) catch {
                  _ => ()
                }
              }
            }
            clear_stale_motions(env.repo_root, item, page_dir)
            let has_thumb = is_regular_file(path_join(page_dir, "preview.png"))
            let has_motion = ensure_motion_gif(
              env, page_dir, cached_page_dir, no_cache,
            )
            render_detail_page(
              env.repo_root,
              item,
              page_dir,
              repo_url,
              has_thumb,
            )
            let entry : Map[String, String] = Map([
              ("source_hash", work.source_hash),
              ("geometry_hash", geometry_hash),
              ("template_hash", work.template_hash),
            ])
            result = Some({
              key,
              card: make_card(item, has_thumb, has_motion~),
              entry,
              tier: "tier2",
            })
          } else {
            println(
              "==> [Tier 3] Geometry changed for \{key}; converting GLB & rendering preview ...",
            )
            @fs.mkdir(page_dir, recursive=true, allow_exist=true) catch {
              _ => ()
            }
            let glb_path = path_join(page_dir, "assembly.glb")
            let png_path = path_join(page_dir, "preview.png")
            let (exp_step_opt, exp_json_opt) = match exploded_extra_args(item) {
              Some(extra) =>
                if generate_exploded_step(env, item, extra, tmp_exploded_path) {
                  (
                    Some(tmp_exploded_path),
                    Some(path_join(page_dir, "explode.json")),
                  )
                } else {
                  (None, None)
                }
              None => (None, None)
            }
            let (glb_proc, has_thumb) = convert_and_render_concurrently(
              env,
              sc,
              tmp_step,
              glb_path,
              png_path,
              exploded_step=exp_step_opt,
              explode_json=exp_json_opt,
            )
            if glb_proc.code != 0 || !is_regular_file(glb_path) {
              let err_txt = glb_proc.stderr.trim().to_owned()
              @cli.eprintln(
                "warning: step_to_glb.py failed for \{item.slug}: \{err_txt}",
              )
            } else {
              copy_motions_if_present(env.repo_root, item, td, page_dir)
              clear_stale_motions(env.repo_root, item, page_dir)
              let has_motion = ensure_motion_gif(
                env, page_dir, cached_page_dir, no_cache,
              )
              render_detail_page(
                env.repo_root,
                item,
                page_dir,
                repo_url,
                has_thumb,
              )
              let entry : Map[String, String] = Map([
                ("source_hash", work.source_hash),
                ("geometry_hash", geometry_hash),
                ("template_hash", work.template_hash),
              ])
              result = Some({
                key,
                card: make_card(item, has_thumb, has_motion~),
                entry,
                tier: "tier3",
              })
            }
          }
        }
      }
      None => ()
    }
  } else {
    println("==> [Tier 3] Building \{key} ...")
    if generate_step(env, item, tmp_step) {
      let geometry_hash = compute_geometry_hash(
        env.repo_root,
        tmp_step,
        tool_versions,
      )
      @fs.mkdir(page_dir, recursive=true, allow_exist=true) catch {
        _ => ()
      }
      let glb_path = path_join(page_dir, "assembly.glb")
      let png_path = path_join(page_dir, "preview.png")
      let (exp_step_opt, exp_json_opt) = match exploded_extra_args(item) {
        Some(extra) =>
          if generate_exploded_step(env, item, extra, tmp_exploded_path) {
            (Some(tmp_exploded_path), Some(path_join(page_dir, "explode.json")))
          } else {
            (None, None)
          }
        None => (None, None)
      }
      let (glb_proc, has_thumb) = convert_and_render_concurrently(
        env,
        sc,
        tmp_step,
        glb_path,
        png_path,
        exploded_step=exp_step_opt,
        explode_json=exp_json_opt,
      )
      if glb_proc.code != 0 || !is_regular_file(glb_path) {
        let err_txt = glb_proc.stderr.trim().to_owned()
        @cli.eprintln(
          "warning: step_to_glb.py failed for \{item.slug}: \{err_txt}",
        )
      } else {
        copy_motions_if_present(env.repo_root, item, td, page_dir)
        clear_stale_motions(env.repo_root, item, page_dir)
        let has_motion = ensure_motion_gif(
          env, page_dir, cached_page_dir, no_cache,
        )
        render_detail_page(env.repo_root, item, page_dir, repo_url, has_thumb)
        let entry : Map[String, String] = Map([
          ("source_hash", work.source_hash),
          ("geometry_hash", geometry_hash),
          ("template_hash", work.template_hash),
        ])
        result = Some({
          key,
          card: make_card(item, has_thumb, has_motion~),
          entry,
          tier: "tier3",
        })
      }
    }
  }

  @fs.rmdir(td, recursive=true, allow_missing=true) catch {
    _ => ()
  }
  result
}

///|
fn parse_int_simple(s : String) -> Int32? {
  let t = s.trim().to_owned()
  if t.length() == 0 {
    return None
  }
  let mut neg = false
  let mut start = 0
  if t[0] == '-' {
    neg = true
    start = 1
  } else if t[0] == '+' {
    start = 1
  }
  if start >= t.length() {
    return None
  }
  let mut acc = 0
  for i in start..<t.length() {
    let c = t[i].unsafe_to_char()
    if c < '0' || c > '9' {
      return None
    }
    acc = acc * 10 + (c.to_int() - '0'.to_int())
  }
  Some(if neg { -acc } else { acc })
}

///|
fn usage() -> Unit {
  println(
    "Usage: build_gh_pages [--out DIR] [--only CSV] [--skip-components] [--style-only] [--cache-from DIR] [--no-cache|--force] [--jobs N] [--repo-url URL]",
  )
}

///|
fn parse_cli_args(
  argv : Array[String],
  default_jobs : Int32,
) -> Result[CliOptions, String] {
  let mut out_dir = "_site"
  let mut only = ""
  let mut skip_components = false
  let mut style_only = false
  let mut cache_from = ""
  let mut no_cache = false
  let mut jobs = default_jobs
  let mut repo_url = "https://github.com/gmlewis/moonbit-step"
  let mut show_help = false

  let mut i = 0
  while i < argv.length() {
    let arg = argv[i]
    i = i + 1
    if arg == "-h" || arg == "--help" {
      show_help = true
    } else if arg == "--out" {
      if i >= argv.length() {
        return Err("missing value for --out")
      }
      out_dir = argv[i]
      i = i + 1
    } else if arg.has_prefix("--out=") {
      out_dir = arg.unsafe_substring(start=6, end=arg.length())
    } else if arg == "--only" {
      if i >= argv.length() {
        return Err("missing value for --only")
      }
      only = argv[i]
      i = i + 1
    } else if arg.has_prefix("--only=") {
      only = arg.unsafe_substring(start=7, end=arg.length())
    } else if arg == "--skip-components" {
      skip_components = true
    } else if arg == "--style-only" {
      style_only = true
    } else if arg == "--cache-from" {
      if i >= argv.length() {
        return Err("missing value for --cache-from")
      }
      cache_from = argv[i]
      i = i + 1
    } else if arg.has_prefix("--cache-from=") {
      cache_from = arg.unsafe_substring(start=13, end=arg.length())
    } else if arg == "--no-cache" || arg == "--force" {
      no_cache = true
    } else if arg == "--jobs" {
      if i >= argv.length() {
        return Err("missing value for --jobs")
      }
      match parse_int_simple(argv[i]) {
        Some(n) => jobs = n
        None => return Err("invalid integer for --jobs: \{argv[i]}")
      }
      i = i + 1
    } else if arg.has_prefix("--jobs=") {
      let raw = arg.unsafe_substring(start=7, end=arg.length())
      match parse_int_simple(raw) {
        Some(n) => jobs = n
        None => return Err("invalid integer for --jobs: \{raw}")
      }
    } else if arg == "--repo-url" {
      if i >= argv.length() {
        return Err("missing value for --repo-url")
      }
      repo_url = argv[i]
      i = i + 1
    } else if arg.has_prefix("--repo-url=") {
      repo_url = arg.unsafe_substring(start=11, end=arg.length())
    } else {
      return Err("unknown argument: \{arg}")
    }
  }
  Ok({
    out_dir,
    only,
    skip_components,
    style_only,
    cache_from,
    no_cache,
    jobs,
    repo_url,
    show_help,
  })
}

///|
fn first_slug_token(slug : String) -> String {
  let n = slug.length()
  let mut i = 0
  while i < n && slug[i] != '-' && slug[i] != '_' {
    i = i + 1
  }
  to_lower_ascii(slug.unsafe_substring(start=0, end=i))
}

///|
fn format_elapsed_tenths(elapsed_ms : Int64) -> String {
  let tenths = if elapsed_ms < 0L { 0L } else { (elapsed_ms + 50L) / 100L }
  let secs = tenths / 10L
  let frac = tenths % 10L
  "\{secs}.\{frac}"
}

///|
async fn run_build(
  argv : Array[String],
  env : BuildEnv,
  default_jobs : Int32,
) -> Int32 {
  let start_ms = @async.now()
  let opts = match parse_cli_args(argv, default_jobs) {
    Ok(o) => o
    Err(msg) => {
      @cli.eprintln("error: \{msg}")
      usage()
      return 2
    }
  }
  if opts.show_help {
    usage()
    return 0
  }

  let jobs = if opts.jobs < 1 { 1 } else { opts.jobs }
  let repo_root = env.repo_root
  let site_dir = if opts.out_dir.has_prefix("/") {
    opts.out_dir
  } else {
    path_join(repo_root, opts.out_dir)
  }

  let cache_dir : String? = if opts.cache_from != "" && !opts.no_cache {
    let cd = if opts.cache_from.has_prefix("/") {
      opts.cache_from
    } else {
      path_join(repo_root, opts.cache_from)
    }
    if is_dir(cd) {
      Some(cd)
    } else {
      None
    }
  } else {
    None
  }

  let only_tokens : Map[String, Bool] = Map([])
  for tok_view in opts.only.split(",") {
    let t = to_lower_ascii(tok_view.trim().to_owned())
    if t != "" {
      only_tokens[t] = true
    }
  }

  let list_res = (env.run_cmd)("./run-example.sh", ["--list"], Some(repo_root))
  if list_res.code != 0 {
    @cli.eprintln(
      "error: ./run-example.sh --list failed (exit \{list_res.code}): \{list_res.stderr}",
    )
    return 1
  }
  let all_items = parse_list_output(
    repo_root,
    list_res.stdout,
    !opts.skip_components,
  )
  let items = if only_tokens.length() > 0 {
    let filtered = all_items.filter(it => {
      only_tokens.contains(to_lower_ascii(it.slug)) ||
      only_tokens.contains(to_lower_ascii(it.cli_arg)) ||
      only_tokens.contains(first_slug_token(it.slug))
    })
    if filtered.length() == 0 {
      @cli.eprintln("error: no examples matched --only \{opts.only}")
      return 2
    }
    filtered
  } else {
    all_items
  }

  if opts.style_only {
    if !(@fs.exists(site_dir) catch { _ => false }) {
      @cli.eprintln(
        "error: --style-only requires an existing \{site_dir} directory",
      )
      return 2
    }
  }

  @fs.mkdir(site_dir, recursive=true, allow_exist=true) catch {
    _ => ()
  }
  @fs.mkdir(path_join(site_dir, "examples"), recursive=true, allow_exist=true) catch {
    _ => ()
  }
  if !opts.skip_components {
    @fs.mkdir(
      path_join(site_dir, "components"),
      recursive=true,
      allow_exist=true,
    ) catch {
      _ => ()
    }
  }

  // Preserve api/ from cache if site_dir/api does not already exist.
  match cache_dir {
    Some(cd) => {
      let cache_api = path_join(cd, "api")
      let site_api = path_join(site_dir, "api")
      if is_dir(cache_api) && !(@fs.exists(site_api) catch { _ => false }) {
        copy_tree(cache_api, site_api)
      }
    }
    None => ()
  }

  let (module_name, version) = read_module_info(repo_root)

  if opts.style_only {
    let cards : Array[Card] = Array()
    for it in items {
      let page_dir = path_join(path_join(site_dir, it.kind), it.slug)
      if !is_dir(page_dir) ||
        !is_regular_file(path_join(page_dir, "assembly.glb")) {
        continue
      }
      let has_thumb = is_regular_file(path_join(page_dir, "preview.png"))
      let has_motion = is_regular_file(path_join(page_dir, "motion-demo.gif"))
      render_detail_page(repo_root, it, page_dir, opts.repo_url, has_thumb)
      cards.push(make_card(it, has_thumb, has_motion~))
    }
    write_catalog_index(site_dir, module_name, version, opts.repo_url, cards)
    let elapsed = format_elapsed_tenths(@async.now() - start_ms)
    println(
      "==> Built \{cards.length()} model page(s) into \{site_dir} in \{elapsed}s",
    )
    return 0
  }

  let sc = (env.find_solidcraft)()
  let tool_versions = (env.get_tool_versions)()
  let use_cache = cache_dir is Some(_) && !opts.no_cache
  let cached_manifest = if use_cache {
    load_manifest(cache_dir)
  } else {
    Map([])
  }
  let manifest_entries = if only_tokens.length() > 0 {
    load_manifest(Some(site_dir))
  } else {
    Map([])
  }

  let cards_by_key : Map[String, Card] = Map([])
  let mut tier1_count = 0
  let mut tier2_count = 0
  let mut tier3_count = 0

  // Phase 1: classify items into Tier 1 hits vs builds needing execution.
  let pending_work : Array[PendingWork] = Array()
  for it in items {
    let key = item_key(it)
    let source_hash = compute_source_hash(repo_root, it, tool_versions)
    let template_hash = compute_template_hash(repo_root, it, opts.repo_url)
    let cached_entry = cached_manifest.get(key).unwrap_or(Map([]))
    let cached_page_dir : String? = match cache_dir {
      Some(cd) => Some(path_join(path_join(cd, it.kind), it.slug))
      None => None
    }
    let page_dir = path_join(path_join(site_dir, it.kind), it.slug)

    let wants_explode = exploded_extra_args(it) is Some(_)
    let is_tier1_hit = match cached_page_dir {
      Some(cpd) =>
        use_cache &&
        is_regular_file(path_join(cpd, "index.html")) &&
        is_regular_file(path_join(cpd, "assembly.glb")) &&
        (!wants_explode || is_regular_file(path_join(cpd, "explode.json"))) &&
        cached_entry.get("source_hash") == Some(source_hash) &&
        cached_entry.get("template_hash") == Some(template_hash)
      None => false
    }
    if is_tier1_hit {
      match cached_page_dir {
        Some(cpd) => {
          println("==> [Tier 1 HIT] Reusing cached \{key}/ verbatim")
          if resolve_path(cpd) != resolve_path(page_dir) {
            if (@fs.exists(page_dir) catch { _ => false }) {
              @fs.rmdir(page_dir, recursive=true, allow_missing=true) catch {
                _ => ()
              }
            }
            copy_tree(cpd, page_dir)
          }
          clear_stale_motions(env.repo_root, it, page_dir)
          let has_thumb = is_regular_file(path_join(page_dir, "preview.png"))
          let has_motion = ensure_motion_gif(
            env,
            page_dir,
            cached_page_dir,
            opts.no_cache,
          )
          cards_by_key[key] = make_card(it, has_thumb, has_motion~)
          manifest_entries[key] = Map([
            ("source_hash", source_hash),
            ("geometry_hash", cached_entry.get("geometry_hash").unwrap_or("")),
            ("template_hash", template_hash),
          ])
          tier1_count = tier1_count + 1
        }
        None => ()
      }
    } else {
      pending_work.push({ item: it, source_hash, template_hash, cached_entry, })
    }
  }

  // Phase 2: pre-compile only needed MoonBit packages once before parallel fan-out.
  if pending_work.length() > 0 {
    let pkg_paths = pending_work.map(w => w.item.pkg_path)
    if !precompile_moonbit(env, pkg_paths) {
      @cli.eprintln("error: moon build failed")
      return 1
    }
  }

  // Phase 3: process non-Tier-1 items in parallel.
  if pending_work.length() > 0 {
    let effective_jobs = if jobs < pending_work.length() {
      jobs
    } else {
      pending_work.length()
    }
    let tasks : Array[async () -> WorkerResult?] = pending_work.map(work => {
      () => {
        process_item_worker(
          env,
          work,
          site_dir,
          cache_dir,
          tool_versions,
          sc,
          opts.repo_url,
          opts.no_cache,
        )
      }
    })
    let results = @async.all(tasks, max_concurrent=effective_jobs) catch {
      err => {
        @cli.eprintln("error: parallel worker pool failed: \{err}")
        return 1
      }
    }
    for res_opt in results {
      match res_opt {
        Some(res) => {
          cards_by_key[res.key] = res.card
          manifest_entries[res.key] = res.entry
          if res.tier == "tier2" {
            tier2_count = tier2_count + 1
          } else {
            tier3_count = tier3_count + 1
          }
        }
        None => ()
      }
    }
  }

  // Prune stale subdirectories on full builds (preserving site_dir/api/).
  if only_tokens.length() == 0 {
    let valid_examples : Map[String, Bool] = Map([])
    let valid_components : Map[String, Bool] = Map([])
    let valid_keys : Map[String, Bool] = Map([])
    for it in all_items {
      valid_keys[item_key(it)] = true
      if it.kind == "examples" {
        valid_examples[it.slug] = true
      } else if it.kind == "components" {
        valid_components[it.slug] = true
      }
    }
    let examples_out_dir = path_join(site_dir, "examples")
    if is_dir(examples_out_dir) {
      let children = @fs.readdir(examples_out_dir, sort=true) catch { _ => [] }
      for child_name in children {
        let child = path_join(examples_out_dir, child_name)
        if is_dir(child) && !valid_examples.contains(child_name) {
          @fs.rmdir(child, recursive=true, allow_missing=true) catch {
            _ => ()
          }
        }
      }
    }
    if !opts.skip_components {
      let components_out_dir = path_join(site_dir, "components")
      if is_dir(components_out_dir) {
        let children = @fs.readdir(components_out_dir, sort=true) catch {
          _ => []
        }
        for child_name in children {
          let child = path_join(components_out_dir, child_name)
          if is_dir(child) && !valid_components.contains(child_name) {
            @fs.rmdir(child, recursive=true, allow_missing=true) catch {
              _ => ()
            }
          }
        }
      }
    }
    let pruned_manifest : Map[String, Map[String, String]] = Map([])
    for k, v in manifest_entries {
      if valid_keys.contains(k) {
        pruned_manifest[k] = v
      }
    }
    save_manifest(site_dir, pruned_manifest)
  } else {
    save_manifest(site_dir, manifest_entries)
  }

  // Emit cards in canonical discovery order, keeping already-built pages from
  // site_dir when --only updates a subset.
  let ordered_cards : Array[Card] = Array()
  let card_sources = if only_tokens.length() == 0 { items } else { all_items }
  for it in card_sources {
    match cards_by_key.get(item_key(it)) {
      Some(c) => ordered_cards.push(c)
      None => {
        let page_dir = path_join(path_join(site_dir, it.kind), it.slug)
        if is_regular_file(path_join(page_dir, "index.html")) {
          let has_thumb = is_regular_file(path_join(page_dir, "preview.png"))
          let has_motion = is_regular_file(
            path_join(page_dir, "motion-demo.gif"),
          )
          ordered_cards.push(make_card(it, has_thumb, has_motion~))
        }
      }
    }
  }
  write_catalog_index(
    site_dir,
    module_name,
    version,
    opts.repo_url,
    ordered_cards,
  )

  let elapsed = format_elapsed_tenths(@async.now() - start_ms)
  println("==> Built \{ordered_cards.length()} model page(s) into \{site_dir}")
  println(
    "==> Summary: \{tier1_count} reused (Tier 1), \{tier2_count} geometry-reused (Tier 2), \{tier3_count} rebuilt (Tier 3) in \{elapsed}s",
  )
  0
}

///|
async fn which_bin(name : String) -> String? {
  let (code, stdout) = @process.collect_stdout("which", [name]) catch {
    _ => return None
  }
  if code == 0 {
    let text = (stdout.text() catch { _ => "" }).trim().to_owned()
    if text != "" {
      return Some(text)
    }
  }
  None
}

///|
async fn real_find_solidcraft() -> String? {
  let env_vars = @env.get_env_vars()
  match env_vars.get("HOME") {
    Some(home) => {
      let home_bin = home + "/tools/bin/solidcraft-cli"
      if is_regular_file(home_bin) &&
        (@fs.can_execute(home_bin) catch { _ => false }) {
        return Some(home_bin)
      }
    }
    None => ()
  }
  which_bin("solidcraft-cli")
}

///|
async fn real_get_tool_versions() -> Map[String, String] {
  let mut solidcraft_ver = "missing"
  match real_find_solidcraft() {
    Some(sc) => {
      let res = @async.with_timeout_opt(10000, () => {
        let (code, stdout, stderr) = @process.collect_output(sc, ["--version"]) catch {
          _ => return "missing"
        }
        if code == 0 {
          let out = (stdout.text() catch { _ => "" }).trim().to_owned()
          if out != "" {
            out
          } else {
            let err = (stderr.text() catch { _ => "" }).trim().to_owned()
            if err != "" {
              err
            } else {
              "present"
            }
          }
        } else {
          "missing"
        }
      }) catch {
        _ => None
      }
      solidcraft_ver = res.unwrap_or("missing")
    }
    None => ()
  }
  let occt_path = match which_bin("occt-draw") {
    Some(p) => p
    None =>
      match which_bin("DRAWEXE") {
        Some(p) => p
        None => "missing"
      }
  }
  Map([("solidcraft-cli", solidcraft_ver), ("occt", occt_path)])
}

///|
async fn real_run_cmd(
  prog : String,
  args : Array[String],
  cwd : String?,
) -> CmdResult {
  let (code, stdout, stderr) = match cwd {
    Some(dir) =>
      @process.collect_output(prog, args, cwd=dir) catch {
        err => return { code: 1, stdout: "", stderr: "\{err}", }
      }
    None =>
      @process.collect_output(prog, args) catch {
        err => return { code: 1, stdout: "", stderr: "\{err}", }
      }
  }
  {
    code,
    stdout: stdout.text() catch {
      _ => ""
    },
    stderr: stderr.text() catch {
      _ => ""
    },
  }
}

///|
async fn real_repo_root() -> String {
  let (code, stdout) = @process.collect_stdout("git", [
    "rev-parse", "--show-toplevel",
  ]) catch {
    _ => (1, b"")
  }
  if code == 0 {
    let root = (stdout.text() catch { _ => "" }).trim().to_owned()
    if root != "" {
      return root
    }
  }
  let (pcode, pout) = @process.collect_stdout("pwd", []) catch { _ => (1, b"") }
  if pcode == 0 {
    let cwd = (pout.text() catch { _ => "" }).trim().to_owned()
    if cwd != "" {
      return cwd
    }
  }
  "."
}

///|
async fn detect_default_jobs() -> Int32 {
  for pair in [("sysctl", ["-n", "hw.ncpu"]), ("nproc", [])] {
    let (cmd, args) = pair
    let (code, stdout) = @process.collect_stdout(cmd, args) catch {
      _ => continue
    }
    if code == 0 {
      let s = (stdout.text() catch { _ => "" }).trim().to_owned()
      match parse_int_simple(s) {
        Some(n) => if n >= 1 { return if n > 6 { 6 } else { n } }
        None => ()
      }
    }
  }
  4
}

///|
async fn main {
  let all_args = @env.args()
  let argv : Array[String] = Array()
  for i in 1..<all_args.length() {
    argv.push(all_args[i])
  }
  let repo_root = real_repo_root()
  let default_jobs = detect_default_jobs()
  let env : BuildEnv = {
    repo_root,
    find_solidcraft: real_find_solidcraft,
    get_tool_versions: real_get_tool_versions,
    run_cmd: real_run_cmd,
  }
  let rc = run_build(argv, env, default_jobs)
  if rc != 0 {
    @env.exit(rc)
  }
}
