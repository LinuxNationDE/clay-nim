# clay-nim

A scalar-only Nim wrapper for [Clay](https://github.com/nicbarker/clay) v0.14.

Clay is a C flexbox-style layout library: one layout pass yields both the draw
commands and the element bounds, so painting and hit-testing read the same
numbers. Clay has no window, renderer or look of its own — this package is
**layout only**. You supply the text measurement callback and draw
`clayCommands()` with whatever renderer you like.

## Why a C shim

Clay's public structs are large and their field order is ABI. A published Nim
binding (`claynim` 0.1.0) mirrored them in Nim and got `Clay_LayoutAlignmentX`
wrong: C declares `LEFT, RIGHT, CENTER`; the binding declared `LEFT, CENTER,
RIGHT`, so a centred card rendered flush right.

`vendor/clay_shim.c` keeps every Clay struct on the C side and passes only
scalars across the boundary. Sizing types, alignments, floating attach points
and render command kinds are plain integer ordinals matching `clay.h`. That
whole class of Nim/C struct-layout mismatch is impossible here.

## Usage

```nim
import clay

clayMeasureProc = proc(text: string, fontSize: float32): float32 =
  float32(text.len) * fontSize * 0.6'f32   # use your real font metrics

clayInit(800, 600)
clayBegin(800, 600, mouseX, mouseY, mouseDown)

clayBox clayBoxCfg("card", w = (clayGrow, 0.0), h = (clayFixed, 80.0)).withBg(0x203040):
  clayText("Hello", 18, 0xFFFFFF)

clayEnd()

for cmd in clayCommands():
  case cmd.kind
  of clayCmdRectangle: drawRect(cmd.rect, clayRgb(cmd.color), clayAlpha(cmd.color))
  of clayCmdText:      drawText(cmd.text, cmd.rect, cmd.fontSize, cmd.color)
  else: discard

let card = clayRect("card")  # bounds from the same layout, for hit-testing
```

Run `nimble example` for a complete program that prints bounds and commands.

### Notes

- `clayMeasureProc` must be set before the first `clayBegin`, and should use
  the same font your renderer uses to paint `clayCmdText`.
- Colours are packed `0xRRGGBBAA` (`clayColor(hex, alpha)` builds one).
  `clayRgb`, `clayAlpha` and `clayChannel` unpack them.
- Strings passed to `clayText` are kept alive by the wrapper until the next
  `clayBegin`, since Clay stores `Clay_String` slices pointing at the chars.
- `clayOpenBg` re-tints the most recently opened element for hover states.
- Floating elements are configured with `asFloating` (pointer capture mode is
  `PASSTHROUGH` so all elements stay reachable for `clayHovered`/`clayRect`).

## Scope

`clay-nim` is a high-level, zero-setup wrapper: `import clay` is enough, and
Clay v0.14 plus the C shim are bundled. It covers the full Clay v0.14 feature
set through scalar functions: layout boxes, text with configurable wrapping
and metrics, borders, floating elements, clipping and scroll containers,
aspect ratio, image/custom elements, render commands, bounds and pointer
queries, error reporting, debug/culling and config limits.

No Clay struct is ever declared in Nim, so upgrading the vendored `clay.h`
cannot silently break ABI.

## License

MIT for the Nim wrapper and C shim; `vendor/clay.h` is Clay v0.14 by Nic Barker
under zlib/libpng, included unmodified. See `LICENSE`.
