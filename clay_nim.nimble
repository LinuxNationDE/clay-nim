version       = "0.1.0"
author        = "LinuxNation"
description   = "Scalar-only Nim wrapper for Clay layout, with a C ABI shim"
license       = "MIT"
srcDir        = "."
installDirs   = @["vendor"]
installFiles  = @["clay.nim"]

requires "nim >= 2.0.0"

task example, "Build and run the minimal example":
  exec "nim c -r --hints:off --mm:orc -o:/tmp/clay_nim_example examples/basic.nim"

task test, "Run the API coverage test":
  exec "nim c -r --hints:off --mm:orc -o:/tmp/clay_nim_coverage tests/coverage.nim"
