///|
priv struct SessionState {
  mut stored : String
  mut baseline : String
  mut pending : Bool
  mut failed : Bool
}

///|
fn session_state() -> SessionState {
  { stored: "", baseline: "", pending: false, failed: false, }
}

///|
extern "js" fn session_read() -> String =
  #| () => {
  #|   try { return localStorage.getItem("MoonKara.v1:" + location.pathname) ?? ""; }
  #|   catch { return ""; }
  #| }

///|
extern "js" fn session_write(expected : String, next : String) -> Int32 =
  #| (expected, next) => {
  #|   try {
  #|     const key = "MoonKara.v1:" + location.pathname;
  #|     if ((localStorage.getItem(key) ?? "") !== expected) return 1;
  #|     if (next) localStorage.setItem(key, next);
  #|     else localStorage.removeItem(key);
  #|     return 0;
  #|   } catch { return 2; }
  #| }

///|
fn Studio::active_session(self : Studio) -> @workspace.Session {
  let v = self.view
  let snapshot : @workspace.Session = {
    song: v.song,
    notes: v.notes,
    evidence: { weak: self.review.weak, estimated: self.review.estimated, },
    name: v.name,
    plain: self.plain,
    readings: self.dictionary_text,
    language: self.locale,
    settings: self.settings,
    row: v.row,
    unit: v.unit,
    ms: v.ms,
  }
  snapshot
}

///|
fn Studio::capture(self : Studio) -> String {
  self.keep_track()
  let m = self.mixer
  let mix : @workspace.Mix = {
    active: m.active,
    tracks: m.slots.map(slot => {
      let s = slot.track.session
      {
        ..slot.track,
        session: { ..s, ms: self.view.ms, language: self.locale, },
      }
    }),
  }
  mix.encode()
}

///|
extern "js" fn session_panel(open : Bool) -> Unit =
  #| open => {
  #|   const d = document.getElementById("sessionPanel");
  #|   if (open) {
  #|     d.showModal(); d.scrollTop = 0;
  #|     const restore = document.getElementById("sessionRestore");
  #|     if (!restore.hidden && !restore.disabled) restore.focus();
  #|   }
  #|   else { d.close(); d.readToken = null; }
  #| }

///|
extern "js" fn session_confirm(message : String) -> Bool =
  #| message => window.confirm(message)

///|
extern "js" fn session_unload_media() -> Unit =
  #| () => document.getElementById("detach").click()

///|
extern "js" fn session_flush(save_changes : () -> Unit) -> Unit =
  #| save => {
  #|   window.addEventListener("pagehide", save);
  #|   document.addEventListener("visibilitychange", () => {
  #|     if (document.hidden) save();
  #|   });
  #| }

///|
extern "js" fn read_session_file(
  loaded : (String) -> Unit,
  failed : () -> Unit,
) -> Unit =
  #| (loaded, failed) => {
  #|   const input = document.getElementById("sessionFile");
  #|   const panel = document.getElementById("sessionPanel");
  #|   const token = panel.readToken = {};
  #|   input.value = "";
  #|   input.onchange = async () => {
  #|     const file = input.files[0];
  #|     if (!file) return;
  #|     if (file.size > 16 * 1024 * 1024) { failed(); return; }
  #|     let source;
  #|     try { source = new TextDecoder("utf-8", {fatal:true}).decode(await file.arrayBuffer()); }
  #|     catch { if (panel.open && panel.readToken === token) failed(); return; }
  #|     if (panel.open && panel.readToken === token) loaded(source);
  #|   };
  #|   input.click();
  #| }

///|
fn Studio::storage_error(self : Studio) -> String {
  self.locale.pick(
    "草稿保存失败，请检查浏览器存储权限或剩余空间，并导出项目文件。",
    "一時保存できません。ブラウザの保存権限と空き容量を確認し、ファイルに保存してください。",
    "Autosave failed. Check browser storage permissions and space, then export your project.",
  )
}

///|
fn Studio::invalid_session(self : Studio, code : String) -> String {
  let l = self.locale
  match code {
    "tracks" =>
      l.pick(
        "歌词轨道配置无效。", "トラックの設定が無効です。",
        "Invalid track settings.",
      )
    "style" =>
      l.pick(
        "字幕样式无效。", "字幕スタイルが無効です。", "Invalid subtitle style.",
      )
    "lyrics" =>
      l.pick(
        "项目歌词格式无效。", "歌詞データが無効です。", "Invalid project lyrics.",
      )
    "position" =>
      l.pick(
        "选中位置无效。", "選択位置が無効です。", "Invalid editor position.",
      )
    "readings" =>
      l.pick(
        "读音词典无效。", "読みの辞書が無効です。", "Invalid reading dictionary.",
      )
    _ =>
      l.pick(
        "无法识别该 MoonKara 项目或版本。", "このプロジェクトまたはバージョンは未対応です。",
        "Unrecognized MoonKara project or version.",
      )
  }
}

///|
fn Studio::session_status(self : Studio) -> Unit {
  let l = self.locale
  let state = self.session
  let present = !state.stored.is_empty()
  attr("sessionPanel", "data-pending", state.pending.to_string())
  text(
    "sessionCurrent",
    l.pick("当前项目", "現在のプロジェクト", "Current project") +
    " · " +
    self.view.name,
  )
  hide("sessionClear", !present)
  hide("sessionRestore", !present)
  hide("sessionKeep", present && !state.failed && !state.pending)
  text(
    "sessionKeep",
    if present {
      l.pick(
        "用当前项目覆盖", "現在の内容で上書き", "Replace draft",
      )
    } else {
      l.pick("保存当前草稿", "一時保存", "Save draft")
    },
  )
  let status = if present {
    match @workspace.decode(state.stored) {
      Ok((s, _)) => {
        let n = s.song.cues.length()
        let draft = if s.plain.is_empty() {
          ""
        } else {
          l.pick(
            " · 有纯文本歌词", " · 歌詞テキストあり", " · Untimed text",
          )
        }
        let info = s.name +
          " · " +
          l.pick("\{n} 行", "\{n} 行", "\{n} lines") +
          " · " +
          clock(s.ms) +
          draft
        disable("sessionRestore", !state.pending && !state.failed)
        if state.pending {
          info +
          "\n" +
          l.pick(
            "请选择恢复、覆盖或清除。选择前已暂停自动保存。",
            "復元、上書き、削除のいずれかを選ぶまで、自動保存は停止します。",
            "Autosave is paused until you restore, replace or clear this draft.",
          )
        } else {
          info +
          "\n" +
          l.pick(
            "已保存到当前浏览器。", "このブラウザに保存しました。",
            "Saved in this browser.",
          )
        }
      }
      Err(code) => {
        disable("sessionRestore", true)
        self.invalid_session(code)
      }
    }
  } else if state.pending {
    l.pick(
      "其他页面已清除草稿，请手动保存以恢复自动保存。", "別のタブで削除されました。一時保存すると自動保存を再開します。",
      "Another tab cleared the draft. Save a draft to resume autosave.",
    )
  } else {
    l.pick(
      "尚无草稿。下次编辑后会自动保存。", "一時保存はありません。次の編集で自動保存します。",
      "No draft yet. Your next edit will be saved automatically.",
    )
  }
  text("sessionStatus", status)
  text("sessionError", if state.failed { self.storage_error() } else { "" })
}

///|
fn Studio::open_session(
  self : Studio,
  source : String,
  restore~ : Bool,
) -> Unit {
  let mix = match @workspace.decode_mix(source) {
    Err(code) => {
      text("sessionError", self.invalid_session(code))
      return
    }
    Ok(doc) => doc
  }
  let state = self.session
  // Restoring at startup only replaces the sample. Later restores and
  // imports also discard edits and audio that may exist in this tab.
  if (!restore && (!state.stored.is_empty() || !self.history.is_empty())) ||
    self.capture() != state.baseline ||
    self.wav is Some(_) {
    guard session_confirm(
      self.locale.pick(
        "将替换当前项目和本地草稿，清空撤销记录并移除音视频。继续吗？",
        "現在のプロジェクトと一時保存を置き換え、履歴と音声・動画を解除します。続けますか？",
        "Replace the current project and draft, clear undo history and detach media?",
      ),
    ) else {
      return
    }
  }
  self.pause()
  let s = mix.tracks[mix.active].session
  for field in ["newName", "newText", "query", "replacement"] {
    set_value(field, "")
  }
  set_checked("lineOnly", false)
  self.mixer.slots = mix.tracks.map(new_slot)
  self.activate(mix.active, s.ms)
  self.locale = s.language
  let language = @workspace.language_code(s.language)
  set_value("language", language)
  set_language(language)
  set_value("offset", "0")
  state.pending = false
  state.failed = false
  state.baseline = state.stored
  session_panel(false)
  // Reuse the editor's detach path to invalidate pending media reads,
  // release object URLs and stem caches, and redraw the new project once.
  session_unload_media()
  if !state.failed && !state.pending {
    notify(
      self.locale.pick(
        "项目已恢复，请重新载入对应的音频或视频。", "プロジェクトを復元しました。対応する音声または動画を開いてください。",
        "Project restored. Reopen the matching audio or video file.",
      ),
    )
  }
}

///|
fn Studio::wire_session(self : Studio) -> Unit {
  let state = self.session
  session_flush(fn() { self.autosave() })
  on("sessionPanel", "cancel", fn() { session_panel(false) })
  on("sessionClose", "click", fn() { session_panel(false) })
  on("project", "click", fn() {
    self.pause()
    let current = session_read()
    if current != state.stored {
      state.stored = current
      state.pending = true
    }
    self.autosave()
    self.session_status()
    session_panel(true)
  })
  on("sessionExport", "click", fn() {
    save("MoonKara.moonkara.json", self.capture())
  })
  on("sessionImport", "click", fn() {
    text("sessionError", "")
    read_session_file(fn(source) { self.open_session(source, restore=false) }, fn() {
      text(
        "sessionError",
        self.locale.pick(
          "读取失败，请选择不超过 16 MiB 的 UTF-8 项目文件。", "16 MiB 以下の UTF-8 プロジェクトを指定してください。",
          "Choose a UTF-8 project file of at most 16 MiB.",
        ),
      )
    })
  })
  on("sessionRestore", "click", fn() {
    self.open_session(state.stored, restore=true)
  })
  on("sessionKeep", "click", fn() {
    if !state.stored.is_empty() &&
      !session_confirm(
        self.locale.pick(
          "要用当前项目覆盖浏览器中的草稿吗？", "現在の内容で一時保存を上書きしますか？",
          "Replace the browser draft with your current project?",
        ),
      ) {
      return
    }
    self.persist(self.capture())
    self.session_status()
  })
  on("sessionClear", "click", fn() {
    guard session_confirm(
      self.locale.pick(
        "仅清除浏览器草稿，当前项目不变。继续吗？", "一時保存のみ削除します。現在の内容は変わりません。続けますか？",
        "Clear the browser draft? Your current project will stay open.",
      ),
    ) else {
      return
    }
    self.persist("")
    self.session_status()
  })
}

///|
fn Studio::session_labels(self : Studio) -> Unit {
  let l = self.locale
  text("projectText", l.pick("项目", "プロジェクト", "Project"))
  let heading = l.pick(
    "项目与草稿", "プロジェクトと一時保存", "Projects and drafts",
  )
  text("sessionTitle", heading)
  title("project", heading)
  title("sessionClose", l.pick("关闭", "閉じる", "Close"))
  text(
    "sessionGuide",
    l.pick(
      "项目文件保存歌词、时间轴、样式、词典和编辑位置。音视频需另行载入。更换浏览器或移动工作台前，请导出项目。",
      "歌詞、タイミング、書式、辞書、編集位置を保存します。音声や動画は別途開いてください。ブラウザの変更や移動前に書き出してください。",
      "Projects include lyrics, timing, style, readings and editor position. Media stays separate. Export before moving the editor or changing browsers.",
    ),
  )
  text(
    "sessionExport",
    l.pick(
      "导出当前项目", "現在の内容を書き出す", "Export current project",
    ),
  )
  text("sessionImport", l.pick("打开项目", "開く", "Open project"))
  text(
    "sessionDraft",
    l.pick(
      "本机自动保存", "このブラウザに自動保存", "Browser autosave",
    ),
  )
  text("sessionRestore", l.pick("恢复草稿", "復元", "Restore draft"))
  text("sessionClear", l.pick("清除草稿", "削除", "Clear draft"))
  attr(
    "project",
    "data-pending",
    (self.session.pending || self.session.failed).to_string(),
  )
}

///|
fn Studio::autosave(self : Studio) -> Unit {
  let state = self.session
  guard !state.pending else { return }
  let data = self.capture()
  guard data != state.baseline else { return }
  self.persist(data)
}

///|
fn Studio::persist(self : Studio, data : String) -> Unit {
  let state = self.session
  match session_write(state.stored, data) {
    0 => {
      state.baseline = if data.is_empty() { self.capture() } else { data }
      state.stored = data
      state.failed = false
      state.pending = false
    }
    1 => {
      state.pending = true
      state.stored = session_read()
      notify(
        self.locale.pick(
          "其他页面修改了草稿，请在“项目”中选择要保留的版本。",
          "別のタブが更新しました。プロジェクトで保存する内容を選んでください。",
          "Another tab changed the draft. Choose a version in Project.",
        ),
      )
    }
    _ => {
      if !state.failed {
        notify(self.storage_error())
      }
      state.failed = true
    }
  }
  self.session_labels()
}

///|
fn Studio::restore_session(self : Studio) -> Unit {
  self.session.stored = session_read()
  self.session.pending = !self.session.stored.is_empty()
  if self.session.pending {
    // A returning user needs to read the recovery options before deciding
    // whether to restore the rest of the project.
    if @workspace.decode(self.session.stored) is Ok((s, _)) {
      self.locale = s.language
      let language = @workspace.language_code(s.language)
      set_value("language", language)
      set_language(language)
    }
    self.session_status()
    session_panel(true)
  }
  self.session.baseline = self.capture()
}
