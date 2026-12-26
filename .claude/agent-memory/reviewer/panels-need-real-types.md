# A test behind an open panel says nothing about the panel

The importer tests called `importFiles` directly and passed, while the panel refused every RTFD file: `UTType(filenameExtension:)`
gives a made-up type for packages such as `rtfd`. Use the named type, and check what the panel lets a person select and confirm.
