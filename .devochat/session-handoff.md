# Handoff DevoTrade

## 2026-12-24 — Perbaikan notifikasi, momentum, chart, News
- Foreground service native Android (AlertPollService) polling alerts dedupe=false 15 dtk; BootReceiver.
- Filter grade mencakup B+; event MOMENTUM dari server dinotifikasi.
- Drawings refresh 4 dtk, bundle basi >25 dtk diganti fallback lokal.
- Tab News: /quant/news/upcoming + /quant/news/analysis (AI arah dampak).
- Source kanonis juga di server /root/DevoTrade, Flutter SDK di /root/flutter.
