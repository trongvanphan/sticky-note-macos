# Leftover processes

2026-12-25. A test copy started with a relative path stayed alive, because `pkill -f` looked for the full path. Keep the
pid from `$!` and stop that. At the end `pgrep -x StickyNote` shows what still runs (`-f` also lists builds and
tests whose path has the name in it). The owner's copy may be in that list: leave it.
