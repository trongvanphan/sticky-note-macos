# Removing needs every check that overwriting has
Every overwrite of a note file compared it with what we last read; no path that removed one did, so text written by a
sync tool could go without a copy. For each guard before a file is replaced, look for it where the file is deleted.
