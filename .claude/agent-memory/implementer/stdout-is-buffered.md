# Standard output into a file

2026-12-25. `print` writes at once to a terminal and in blocks to a file or pipe. `scripts/measure.sh` reads the app's
output from a file, so a line in measure mode has to be flushed (`fflush(stdout)` or `setvbuf` with `_IOLBF`). Otherwise
the script waits ten seconds and reports that nothing was printed.
