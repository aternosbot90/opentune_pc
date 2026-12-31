# Line-by-Line Replica Plan (Kunal, 2026-12-30)
Time ki tension nahi. Har Kotlin file -> Swift equivalent, checklist tick hoti jayegi.
Order (foundation first):
1. :innertube models (typed renderers) + body/response
2. :innertube pages (Album/Artist/Home/Search/Next/Playlist/...) + YouTube.kt/InnerTube.kt deep
3. :kugou :lrclib :simpmusic :betterlyrics :lastfm (small modules, exact)
4. :spotify :canvas :shazamkit :kizzy :jossredconnect
5. app: constants/models/db/entities/DAO
6. app: playback (MusicService, queues, automix, crossfade, download)
7. app: lyrics providers + utils
8. app: ai + together + spotify/discord glue
9. app: ui/component (54 files, ek-ek)
10. app: ui/menu (15 files)
11. app: ui/player (Player/PlayerComponents/Lyrics/Queue/Thumbnail)
12. app: ui/screens (83 files) + viewmodels (31)
13. app: ui/theme + MainActivity/App + widget + strings/localization (hi first)
14. Compile audit + IPA build fix loop with Kunal's logs
Rule: jo iOS me impossible hai, caption + report, baaki sab.
Progress: Phase 1 batch 1 (innertube models) started 2026-12-30.
