///|
pub fn sync_summary(report : @audio.Sync, l : Locale) -> String {
  let lag = report.lag_ms.unwrap_or(0)
  let trend = report.change_ms.unwrap_or(0)
  let reason = match report.kind {
    "fixed" if lag == 0 =>
      l.pick(
        "已同步（10 ms 精度）", "同期済み（10 ms 単位）", "In sync (10 ms resolution)",
      )
    "fixed" if lag > 0 =>
      l.pick(
        "对比音轨晚 \{lag} ms",
        "比較音源が \{lag} ms 遅い",
        "Comparison is \{lag} ms late",
      )
    "fixed" =>
      l.pick(
        "对比音轨早 \{-lag} ms",
        "比較音源が \{-lag} ms 早い",
        "Comparison is \{-lag} ms early",
      )
    "drift" =>
      l.pick(
        "偏差逐渐变化", "時間差が徐々に変化", "Gradual drift",
      ) +
      " · \{trend} ms"
    "splice" =>
      l.pick(
        "时间差突变，请复查剪辑点", "編集点を確認", "Possible splice",
      ) +
      " · \{trend} ms"
    _ =>
      l.pick(
        "证据不足，请分段试听。", "判定不能。試聴してください。",
        "Inconclusive. Check by ear.",
      )
  }
  let window = match report.interval_ms {
    Some((a, b)) => " (\{a}–\{b} ms)"
    None => ""
  }
  reason + window
}
