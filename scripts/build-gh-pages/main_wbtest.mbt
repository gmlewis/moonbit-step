///|
fn make_step_text(
  timestamp : String,
  version : String,
  cmd : String,
  coords : String,
) -> String {
  (
    $|ISO-10303-21;
    $|HEADER;
    $|FILE_DESCRIPTION(('MoonBit STEP'),'2;1');
    $|FILE_NAME('model.step','\{timestamp}',('author'),('org'),'\{version}','\{cmd}','');
    $|FILE_SCHEMA(('AP214'));
    $|ENDSEC;
    $|DATA;
    $|#1 = CARTESIAN_POINT('',(\{coords}));
    $|#2 = DIRECTION('',(0.0,0.0,1.0));
    $|ENDSEC;
    $|END-ISO-10303-21;
    $|
  )
}

///|
const FAKE_LIST_OUTPUT : String =
  #|Examples (./run-example.sh <number> [options]):
  #|  01  demo-box                       A simple demo box
  #|
  #|Component examples (./run-example.sh components/<name> [options], or just <name>):
  #|  bearing                        Deep-groove ball bearing
  #|

///|
async fn write_text_file(path : String, text : String) -> Unit {
  @fs.mkdir(path_parent(path), recursive=true, allow_exist=true)
  @fs.write_file(path, text, create_mode=@fs.CreateOrTruncate)
}

///|
async fn make_fake_repo(root : String) -> String {
  let repo = path_join(root, "moonbit-step")
  write_text_file(
    path_join(repo, "moon.mod"),
    "name = \"gmlewis/step\"\nversion = \"0.2.28\"\n",
  )
  write_text_file(
    path_join(repo, "cad/moon.pkg"),
    "import {\n}\n\nimport {\n  \"gmlewis/step/testonly\",\n} for \"test\"\n\nimport {\n  \"gmlewis/step/wbtestonly\",\n} for \"wbtest\"\n",
  )
  write_text_file(
    path_join(repo, "cad/solid.mbt"),
    "pub fn box() -> Int { 42 }\n",
  )
  write_text_file(
    path_join(repo, "cad/solid_test.mbt"),
    "test { assert_eq(42, 42) }\n",
  )
  write_text_file(
    path_join(repo, "cad/solid_wbtest.mbt"),
    "test { assert_eq(42, 42) }\n",
  )
  write_text_file(
    path_join(repo, "cad/pkg.generated.mbti"),
    "package \"gmlewis/step/cad\"\n",
  )
  write_text_file(path_join(repo, "cad/README.md"), "# cad\n")

  write_text_file(path_join(repo, "testonly/moon.pkg"), "import {\n}\n")
  write_text_file(
    path_join(repo, "testonly/helper.mbt"),
    "pub fn unused() -> Int { 0 }\n",
  )
  write_text_file(path_join(repo, "wbtestonly/moon.pkg"), "import {\n}\n")
  write_text_file(
    path_join(repo, "wbtestonly/helper.mbt"),
    "pub fn wb_unused() -> Int { 0 }\n",
  )

  write_text_file(
    path_join(repo, "components/motion/moon.pkg"),
    "import {\n  \"gmlewis/step/cad\",\n}\n",
  )
  write_text_file(
    path_join(repo, "components/motion/bearing.mbt"),
    "pub fn make_bearing() -> Int { 7 }\n",
  )

  write_text_file(
    path_join(repo, "run-example.sh"),
    "#!/usr/bin/env bash\nexit 0\n",
  )
  write_text_file(path_join(repo, "scripts/step_to_glb.py"), "# step_to_glb\n")
  write_text_file(
    path_join(repo, "scripts/render-step/main.mbt"),
    "// render_step\n",
  )
  write_text_file(path_join(repo, "scripts/viewer.js"), "// viewer\n")
  write_text_file(
    path_join(repo, "scripts/build-gh-pages/main.mbt"),
    "// build_gh_pages\n",
  )

  // Top-level example 01-demo-box (with cmd/ subpackage)
  let ex1 = path_join(repo, "examples/01-demo-box")
  write_text_file(
    path_join(ex1, "moon.pkg"),
    "import {\n  \"gmlewis/step/cad\",\n}\n",
  )
  write_text_file(path_join(ex1, "main.mbt"), "pub fn run() -> Int { 1 }\n")
  write_text_file(path_join(ex1, "main_test.mbt"), "test { assert_eq(1, 1) }\n")
  write_text_file(
    path_join(ex1, "README.md"),
    "# Demo Box\n\nA simple demo box.\n",
  )
  write_text_file(
    path_join(ex1, "cmd/moon.pkg"),
    "import {\n  \"gmlewis/step/examples/01-demo-box\",\n}\n",
  )
  write_text_file(path_join(ex1, "cmd/main.mbt"), "fn main { () }\n")

  // Component example bearing
  let comp = path_join(repo, "components/examples/bearing")
  write_text_file(
    path_join(comp, "moon.pkg"),
    "import {\n  \"gmlewis/step/components/motion\",\n}\n",
  )
  write_text_file(path_join(comp, "main.mbt"), "fn main { () }\n")
  write_text_file(path_join(comp, "main_test.mbt"), "test { () }\n")

  repo
}

///|
fn find_flag_value(args : Array[String], flag : String) -> String {
  for i in 0..<(args.length() - 1) {
    if args[i] == flag {
      return args[i + 1]
    }
  }
  ""
}

///|
fn array_contains(arr : Array[String], target : String) -> Bool {
  for x in arr {
    if x == target {
      return true
    }
  }
  false
}

///|
async test "hash_step_data ignores header and detects data change" {
  let td = @fs.tmpdir(prefix="bgp-test-hash-")
  let p1 = path_join(td, "a.step")
  let p2 = path_join(td, "b.step")
  let p3 = path_join(td, "c.step")
  write_text_file(
    p1,
    make_step_text(
      "2026-01-01T00:00:00", "0.1.0", "MOONBIT_STEP_COMMAND=foo", "0.0,0.0,0.0",
    ),
  )
  write_text_file(
    p2,
    make_step_text(
      "2026-12-02T12:34:56", "0.2.28", "MOONBIT_STEP_COMMAND=bar", "0.0,0.0,0.0",
    ),
  )
  write_text_file(
    p3,
    make_step_text(
      "2026-12-02T12:34:56", "0.2.28", "MOONBIT_STEP_COMMAND=bar", "1.0,2.0,3.0",
    ),
  )
  let h1 = hash_step_data(p1)
  let h2 = hash_step_data(p2)
  let h3 = hash_step_data(p3)
  assert_eq(h1, h2)
  assert_not_eq(h1, h3)

  // Fallback when no DATA; line
  let plain1 = path_join(td, "plain1.step")
  let plain2 = path_join(td, "plain2.step")
  write_text_file(plain1, "no data marker here A\n")
  write_text_file(plain2, "no data marker here B\n")
  assert_not_eq(hash_step_data(plain1), hash_step_data(plain2))

  @fs.rmdir(td, recursive=true, allow_missing=true)
}

///|
async test "collect_item_source_files resolves transitive imports and excludes tests" {
  let td = @fs.tmpdir(prefix="bgp-test-collect-")
  let repo = make_fake_repo(td)
  let ex_files = collect_item_source_files(repo, "examples/01-demo-box")

  assert_true(
    array_contains(
      ex_files,
      resolve_path(path_join(repo, "examples/01-demo-box/main.mbt")),
    ),
  )
  assert_true(
    array_contains(
      ex_files,
      resolve_path(path_join(repo, "examples/01-demo-box/cmd/main.mbt")),
    ),
  )
  assert_true(
    array_contains(ex_files, resolve_path(path_join(repo, "cad/solid.mbt"))),
  )
  assert_true(
    array_contains(ex_files, resolve_path(path_join(repo, "moon.mod"))),
  )
  assert_true(
    array_contains(ex_files, resolve_path(path_join(repo, "run-example.sh"))),
  )
  assert_true(
    array_contains(
      ex_files,
      resolve_path(path_join(repo, "scripts/step_to_glb.py")),
    ),
  )
  assert_true(
    array_contains(
      ex_files,
      resolve_path(path_join(repo, "scripts/render-step/main.mbt")),
    ),
  )

  // Excluded: tests, wbtests, markdown, .mbti, test-only imports
  assert_false(
    array_contains(
      ex_files,
      resolve_path(path_join(repo, "examples/01-demo-box/main_test.mbt")),
    ),
  )
  assert_false(
    array_contains(
      ex_files,
      resolve_path(path_join(repo, "cad/solid_test.mbt")),
    ),
  )
  assert_false(
    array_contains(
      ex_files,
      resolve_path(path_join(repo, "cad/solid_wbtest.mbt")),
    ),
  )
  assert_false(
    array_contains(
      ex_files,
      resolve_path(path_join(repo, "cad/pkg.generated.mbti")),
    ),
  )
  assert_false(
    array_contains(ex_files, resolve_path(path_join(repo, "cad/README.md"))),
  )
  assert_false(
    array_contains(
      ex_files,
      resolve_path(path_join(repo, "testonly/helper.mbt")),
    ),
  )
  assert_false(
    array_contains(
      ex_files,
      resolve_path(path_join(repo, "wbtestonly/helper.mbt")),
    ),
  )
  assert_false(
    array_contains(
      ex_files,
      resolve_path(path_join(repo, "components/motion/bearing.mbt")),
    ),
  )

  // Component example resolves transitive components/motion -> cad
  let comp_files = collect_item_source_files(
    repo, "components/examples/bearing",
  )
  assert_true(
    array_contains(
      comp_files,
      resolve_path(path_join(repo, "components/examples/bearing/main.mbt")),
    ),
  )
  assert_true(
    array_contains(
      comp_files,
      resolve_path(path_join(repo, "components/motion/bearing.mbt")),
    ),
  )
  assert_true(
    array_contains(comp_files, resolve_path(path_join(repo, "cad/solid.mbt"))),
  )
  assert_false(
    array_contains(
      comp_files,
      resolve_path(path_join(repo, "components/examples/bearing/main_test.mbt")),
    ),
  )

  @fs.rmdir(td, recursive=true, allow_missing=true)
}

///|
async test "tier1, tier2, tier3 caching, pruning, and api preservation" {
  let td = @fs.tmpdir(prefix="bgp-test-tiers-")
  let repo = make_fake_repo(td)
  let site_dir = path_join(repo, "_site")
  let cache_dir = path_join(td, "remote-cache")
  let tool_versions : Map[String, String] = Map([
    ("solidcraft-cli", "1.2.3"),
    ("occt", "/usr/bin/DRAWEXE"),
  ])

  // Pre-populate cache_dir/api to verify api/ preservation.
  write_text_file(
    path_join(cache_dir, "api/step/index.html"),
    "<html>step api docs</html>",
  )

  let coords : Map[String, String] = Map([
    ("01-demo-box", "0.0,0.0,0.0"),
    ("components/bearing", "1.0,1.0,1.0"),
  ])
  let recorded_cmds : Array[Array[String]] = Array()

  let fake_run : async (String, Array[String], String?) -> CmdResult = (
    prog,
    args,
    _cwd,
  ) => {
    let full : Array[String] = [prog]
    for a in args {
      full.push(a)
    }
    recorded_cmds.push(full)
    if prog == "./run-example.sh" && args.length() == 1 && args[0] == "--list" {
      return { code: 0, stdout: FAKE_LIST_OUTPUT, stderr: "", }
    }
    if prog == "moon" {
      return { code: 0, stdout: "", stderr: "", }
    }
    if prog == "./run-example.sh" {
      let cli_arg = args[0]
      let eval_out = find_flag_value(args, "--eval")
      let step_out = if eval_out != "" {
        eval_out
      } else {
        find_flag_value(args, "-o")
      }
      let c = coords.get(cli_arg).unwrap_or("0.0,0.0,0.0")
      write_text_file(
        step_out,
        make_step_text("2026-12-02T00:00:00", "0.2.28", "test", c),
      ) catch {
        _ => ()
      }
      return { code: 0, stdout: "", stderr: "", }
    }
    if prog.has_suffix("step_to_glb.py") {
      let step_in = args[0]
      let glb_out = find_flag_value(args, "-o")
      let data_hash = hash_step_data(step_in)
      write_text_file(glb_out, "GLB:\{data_hash}") catch {
        _ => ()
      }
      return { code: 0, stdout: "", stderr: "", }
    }
    if prog == "/fake/solidcraft-cli" &&
      args.length() >= 1 &&
      args[0] == "snapshot" {
      let png_out = find_flag_value(args, "--out")
      let sb = StringBuilder()
      sb.write_string("PNG_HEADER_")
      for _ in 0..<120 {
        sb.write_char('X')
      }
      write_text_file(png_out, sb.to_string()) catch {
        _ => ()
      }
      return { code: 0, stdout: "", stderr: "", }
    }
    { code: 1, stdout: "", stderr: "unexpected command: \{prog}", }
  }

  let env : BuildEnv = {
    repo_root: repo,
    find_solidcraft: () => Some("/fake/solidcraft-cli"),
    get_tool_versions: () => tool_versions,
    run_cmd: fake_run,
  }

  // 1) Cold build (Tier 3) into cache_dir
  let rc1 = run_build(["--out", cache_dir, "--jobs", "2"], env, 2)
  assert_eq(rc1, 0)
  assert_true(is_regular_file(path_join(cache_dir, "manifest.json")))
  assert_true(
    is_regular_file(path_join(cache_dir, "examples/01-demo-box/index.html")),
  )
  assert_true(
    is_regular_file(path_join(cache_dir, "examples/01-demo-box/assembly.glb")),
  )
  assert_true(
    is_regular_file(path_join(cache_dir, "examples/01-demo-box/preview.png")),
  )
  assert_true(
    is_regular_file(path_join(cache_dir, "components/bearing/index.html")),
  )
  assert_true(
    is_regular_file(path_join(cache_dir, "components/bearing/assembly.glb")),
  )
  assert_true(
    is_regular_file(path_join(cache_dir, "components/bearing/preview.png")),
  )
  assert_true(is_regular_file(path_join(cache_dir, "api/step/index.html")))

  let moon_cmds1 = recorded_cmds.filter(c => c[0] == "moon")
  assert_eq(moon_cmds1.length(), 1)
  assert_eq(moon_cmds1[0], [
    "moon", "build", "components/examples/bearing", "examples/01-demo-box",
  ])

  // 2) Tier 1 cache hit: nothing changed -> skips moon build & all generation/render!
  recorded_cmds.clear()
  let rc2 = run_build(
    ["--out", site_dir, "--cache-from", cache_dir, "--jobs", "2"],
    env,
    2,
  )
  assert_eq(rc2, 0)
  let non_list_cmds = recorded_cmds.filter(c => {
    !(c.length() == 2 && c[0] == "./run-example.sh" && c[1] == "--list")
  })
  assert_eq(non_list_cmds.length(), 0)
  assert_true(
    is_regular_file(path_join(site_dir, "examples/01-demo-box/index.html")),
  )
  assert_true(
    is_regular_file(path_join(site_dir, "components/bearing/index.html")),
  )
  assert_true(is_regular_file(path_join(site_dir, "api/step/index.html")))

  // Add stale directories under examples/ and components/ to verify pruning
  write_text_file(path_join(site_dir, "examples/99-stale/index.html"), "stale")
  write_text_file(
    path_join(site_dir, "components/stale_comp/index.html"),
    "stale",
  )

  // 3) Tier 2 geometry reuse (same-dir cache): edit example source, STEP DATA unchanged
  write_text_file(
    path_join(repo, "examples/01-demo-box/main.mbt"),
    "// comment-only edit\npub fn run() -> Int { 1 }\n",
  )
  recorded_cmds.clear()
  let rc3 = run_build(
    ["--out", site_dir, "--cache-from", site_dir, "--jobs", "2"],
    env,
    2,
  )
  assert_eq(rc3, 0)
  let moon_cmds3 = recorded_cmds.filter(c => c[0] == "moon")
  assert_eq(moon_cmds3, [["moon", "build", "examples/01-demo-box"]])
  let gen_cmds3 = recorded_cmds.filter(c => {
    c[0] == "./run-example.sh" && c.length() > 1 && c[1] != "--list"
  })
  assert_eq(gen_cmds3.length(), 1)
  assert_eq(gen_cmds3[0][1], "01-demo-box")
  // step_to_glb.py and solidcraft-cli snapshot skipped completely!
  assert_false(recorded_cmds.iter().any(c => c[0].has_suffix("step_to_glb.py")))
  assert_false(recorded_cmds.iter().any(c => c[0] == "/fake/solidcraft-cli"))
  // Stale dirs removed, api/ preserved!
  assert_false(@fs.exists(path_join(site_dir, "examples/99-stale")))
  assert_false(@fs.exists(path_join(site_dir, "components/stale_comp")))
  assert_true(is_regular_file(path_join(site_dir, "api/step/index.html")))

  let m2 = load_manifest(Some(site_dir))
  let old_geom_hash = m2
    .get("examples/01-demo-box")
    .unwrap_or(Map([]))
    .get("geometry_hash")
    .unwrap_or("")
  assert_not_eq(old_geom_hash, "")

  // 4) Tier 3 geometry change: edit source AND change STEP DATA coordinates
  write_text_file(
    path_join(repo, "examples/01-demo-box/main.mbt"),
    "// geometry changed\npub fn run() -> Int { 2 }\n",
  )
  coords["01-demo-box"] = "9.0,8.0,7.0"
  recorded_cmds.clear()
  let rc4 = run_build(
    ["--out", site_dir, "--cache-from", site_dir, "--jobs", "2"],
    env,
    2,
  )
  assert_eq(rc4, 0)
  assert_true(recorded_cmds.iter().any(c => c[0].has_suffix("step_to_glb.py")))
  assert_true(
    recorded_cmds
    .iter()
    .any(c => {
      c[0] == "/fake/solidcraft-cli" && c.length() > 1 && c[1] == "snapshot"
    }),
  )
  let m3 = load_manifest(Some(site_dir))
  let new_geom_hash = m3
    .get("examples/01-demo-box")
    .unwrap_or(Map([]))
    .get("geometry_hash")
    .unwrap_or("")
  assert_not_eq(old_geom_hash, new_geom_hash)
  assert_true(is_regular_file(path_join(site_dir, "api/step/index.html")))

  @fs.rmdir(td, recursive=true, allow_missing=true)
}

///|
test "make_card and render_cards_html prefer motion-demo.gif and emit 3D Motion badge" {
  let item : CatalogItem = {
    kind: "examples",
    cli_arg: "38-planetary-gearbox",
    slug: "38-planetary-gearbox",
    rel_url: "examples/38-planetary-gearbox/",
    title: "Planetary Gearbox",
    desc: "Herringbone planetary gearbox",
    cmd: "./run-example.sh 38 --view",
    pkg_path: "examples/38-planetary-gearbox",
    src_path: "examples/38-planetary-gearbox",
  }

  //
  // Static card uses preview.png and has no 3D Motion badge.
  let static_card = make_card(item, true)
  assert_eq(static_card.thumb, "examples/38-planetary-gearbox/preview.png")
  assert_false(static_card.has_motion)
  let static_html = render_cards_html([static_card])
  assert_true(static_html.contains("examples/38-planetary-gearbox/preview.png"))
  assert_false(static_html.contains("thumb-badge"))

  //
  // Motion card prefers motion-demo.gif and renders the 3D Motion badge.
  let motion_card = make_card(item, true, has_motion=true)
  assert_eq(motion_card.thumb, "examples/38-planetary-gearbox/motion-demo.gif")
  assert_true(motion_card.has_motion)
  let motion_html = render_cards_html([motion_card])
  assert_true(
    motion_html.contains("examples/38-planetary-gearbox/motion-demo.gif"),
  )
  assert_true(
    motion_html.contains("<span class=\"thumb-badge\">3D Motion</span>"),
  )
}

///|
async test "ensure_motion_gif invokes runner with explode.json and reuses cache" {
  let td = @fs.tmpdir(prefix="bgp-test-motion-gif-")
  let repo = path_join(td, "repo")
  let page_dir = path_join(td, "site/examples/40-split-ring-planetary")
  let cache_page_dir = path_join(td, "cache/examples/40-split-ring-planetary")
  write_text_file(
    path_join(repo, "tools/motion-gif/run.sh"),
    "#!/usr/bin/env bash\nexit 0\n",
  )
  write_text_file(path_join(page_dir, "assembly.gltf"), "{\"asset\":{}}")
  write_text_file(path_join(page_dir, "motions.json"), "{\"motions\":[]}")
  write_text_file(path_join(page_dir, "explode.json"), "{\"parts\":{}}")

  //
  let recorded : Array[Array[String]] = Array()
  let fake_run : async (String, Array[String], String?) -> CmdResult = (
    prog,
    args,
    _cwd,
  ) => {
    let full : Array[String] = [prog]
    for a in args {
      full.push(a)
    }
    recorded.push(full)
    if prog.has_suffix("tools/motion-gif/run.sh") {
      let out_gif = find_flag_value(args, "--out")
      let sb = StringBuilder()
      sb.write_string("GIF89a_")
      for _ in 0..<120 {
        sb.write_char('G')
      }
      write_text_file(out_gif, sb.to_string()) catch {
        _ => ()
      }
      return { code: 0, stdout: "", stderr: "", }
    }
    { code: 1, stdout: "", stderr: "unexpected: \{prog}", }
  }
  let env : BuildEnv = {
    repo_root: repo,
    find_solidcraft: () => None,
    get_tool_versions: () => Map([]),
    run_cmd: fake_run,
  }

  //
  // 1) Generates motion-demo.gif and forwards --explode when explode.json exists.
  let ok1 = ensure_motion_gif(env, page_dir, None, false)
  assert_true(ok1)
  assert_eq(recorded.length(), 1)
  assert_true(array_contains(recorded[0], "--explode"))
  assert_true(file_size_gt(path_join(page_dir, "motion-demo.gif"), 100L))

  //
  // 2) Reuses existing motion-demo.gif without invoking the runner again.
  recorded.clear()
  let ok2 = ensure_motion_gif(env, page_dir, None, false)
  assert_true(ok2)
  assert_eq(recorded.length(), 0)

  //
  // 3) Reuses cached motion-demo.gif into a fresh page_dir when motions match.
  @fs.mkdir(cache_page_dir, recursive=true, allow_exist=true)
  copy_file(
    path_join(page_dir, "motion-demo.gif"),
    path_join(cache_page_dir, "motion-demo.gif"),
  )
  write_text_file(path_join(cache_page_dir, "motions.json"), "{\"motions\":[]}")
  let page_dir2 = path_join(td, "site2/examples/40-split-ring-planetary")
  write_text_file(path_join(page_dir2, "motions.json"), "{\"motions\":[]}")
  let ok3 = ensure_motion_gif(env, page_dir2, Some(cache_page_dir), false)
  assert_true(ok3)
  assert_eq(recorded.length(), 0)
  assert_true(file_size_gt(path_join(page_dir2, "motion-demo.gif"), 100L))

  //
  // 4) Does not reuse a cached GIF when motions.json changed.
  let page_dir3 = path_join(td, "site3/examples/40-split-ring-planetary")
  write_text_file(
    path_join(page_dir3, "motions.json"),
    "{\"motions\":[{\"name\":\"changed\"}]}",
  )
  write_text_file(path_join(page_dir3, "assembly.gltf"), "{\"asset\":{}}")
  let ok4 = ensure_motion_gif(env, page_dir3, Some(cache_page_dir), false)
  assert_true(ok4)
  assert_eq(recorded.length(), 1)
  assert_true(file_size_gt(path_join(page_dir3, "motion-demo.gif"), 100L))

  //
  @fs.rmdir(td, recursive=true, allow_missing=true)
}

///|
async test "item_supports_motions scans only the item package sources" {
  let td = @fs.tmpdir(prefix="bgp-test-motion-detect-")

  //
  // Package with its own motion call supports motions.
  let repo = path_join(td, "repo")
  write_text_file(
    path_join(repo, "components/examples/good/main.mbt"),
    "fn main { let _ = @output.handle_motion_output(args, \"good\", clips) }\n",
  )
  let good : CatalogItem = {
    kind: "components",
    cli_arg: "components/good",
    slug: "good",
    rel_url: "components/good/",
    title: "Good",
    desc: "Good",
    cmd: "./run-example.sh good --view",
    pkg_path: "components/examples/good",
    src_path: "components/examples/good",
  }
  assert_true(item_supports_motions(repo, good))

  //
  // A transitive helper containing handle_motion_output must not count.
  let bad : CatalogItem = {
    ..good,
    cli_arg: "components/bad",
    slug: "bad",
    rel_url: "components/bad/",
    pkg_path: "components/examples/bad",
    src_path: "components/examples/bad",
  }
  write_text_file(
    path_join(repo, "components/examples/bad/main.mbt"),
    "fn main { () }\n",
  )
  write_text_file(
    path_join(repo, "components/common/output.mbt"),
    "pub fn handle_motion_output() { () }\n",
  )
  assert_false(item_supports_motions(repo, bad))

  //
  @fs.rmdir(td, recursive=true, allow_missing=true)
}

///|
async test "clear_stale_motions drops motion assets for packages without motion" {
  let td = @fs.tmpdir(prefix="bgp-test-clear-motions-")
  let repo = path_join(td, "repo")
  let page_dir = path_join(td, "site/components/sample")
  let item : CatalogItem = {
    kind: "components",
    cli_arg: "components/sample",
    slug: "sample",
    rel_url: "components/sample/",
    title: "Sample",
    desc: "Sample",
    cmd: "./run-example.sh sample --view",
    pkg_path: "components/examples/sample",
    src_path: path_join(td, "src/sample"),
  }

  //
  // A static-only package removes motion assets left by an earlier build.
  write_text_file(
    path_join(repo, "components/examples/sample/main.mbt"),
    "fn main { () }\n",
  )
  write_text_file(path_join(page_dir, "motions.json"), "{\"motions\":[]}")
  write_text_file(path_join(page_dir, "motion-demo.gif"), "old-gif")
  clear_stale_motions(repo, item, page_dir)
  assert_false(is_regular_file(path_join(page_dir, "motions.json")))
  assert_false(is_regular_file(path_join(page_dir, "motion-demo.gif")))

  //
  // A package that defines motion clips keeps its motion assets.
  write_text_file(
    path_join(repo, "components/examples/sample/main.mbt"),
    "fn main { let _ = handle_motion_output() }\n",
  )
  write_text_file(path_join(page_dir, "motions.json"), "{\"motions\":[]}")
  write_text_file(path_join(page_dir, "motion-demo.gif"), "new-gif")
  clear_stale_motions(repo, item, page_dir)
  assert_true(is_regular_file(path_join(page_dir, "motions.json")))
  assert_true(is_regular_file(path_join(page_dir, "motion-demo.gif")))

  //
  @fs.rmdir(td, recursive=true, allow_missing=true)
}

///|
async test "copy_motions_if_present replaces changed motions and drops stale GIF" {
  let td = @fs.tmpdir(prefix="bgp-test-copy-motions-")
  let repo = path_join(td, "repo")
  let work_dir = path_join(td, "work")
  let page_dir = path_join(td, "site/components/sample")
  let item : CatalogItem = {
    kind: "components",
    cli_arg: "components/sample",
    slug: "sample",
    rel_url: "components/sample/",
    title: "Sample",
    desc: "Sample",
    cmd: "./run-example.sh sample --view",
    pkg_path: "components/examples/sample",
    src_path: path_join(td, "src/sample"),
  }

  //
  // First copy writes motions.json; a stale GIF is removed only when changed.
  write_text_file(path_join(work_dir, "motions.json"), "{\"motions\":[1]}")
  write_text_file(path_join(page_dir, "motion-demo.gif"), "old-gif")
  copy_motions_if_present(repo, item, work_dir, page_dir)
  assert_true(
    same_file_contents(
      path_join(work_dir, "motions.json"),
      path_join(page_dir, "motions.json"),
    ),
  )
  assert_false(is_regular_file(path_join(page_dir, "motion-demo.gif")))

  //
  // Identical content keeps an existing GIF.
  write_text_file(path_join(page_dir, "motion-demo.gif"), "kept-gif")
  copy_motions_if_present(repo, item, work_dir, page_dir)
  assert_true(is_regular_file(path_join(page_dir, "motion-demo.gif")))

  //
  // Changed content replaces motions.json and removes the stale GIF.
  write_text_file(path_join(work_dir, "motions.json"), "{\"motions\":[2]}")
  copy_motions_if_present(repo, item, work_dir, page_dir)
  assert_true(
    same_file_contents(
      path_join(work_dir, "motions.json"),
      path_join(page_dir, "motions.json"),
    ),
  )
  assert_false(is_regular_file(path_join(page_dir, "motion-demo.gif")))

  //
  @fs.rmdir(td, recursive=true, allow_missing=true)
}
