# What plutil does not see

2026-12-25. `plutil -lint` reports a missing semicolon or quote in a `.strings` file, but says OK when the last entry is
cut off (`"a" = "b"; "c = `). The entry is then missing. A green `scripts/build-app.sh` therefore does not prove that all
translations are there. The test that compares the keys does.
