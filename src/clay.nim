# clay-nim: a scalar-only Nim wrapper around Clay (nicbarker/clay v0.14).
#
# Clay is a C flexbox-style layout library: one layout pass yields both the
# render commands and the element bounds, so painting and hit-testing read
# the same numbers.
#
# WHY A C SHIM
# Clay's structs are large and their field order is ABI. A published Nim
# binding (claynim 0.1.0) mirrored them and got Clay_LayoutAlignmentX wrong:
# C declares LEFT, RIGHT, CENTER; the binding declared LEFT, CENTER, RIGHT.
# Keeping every Clay struct on the C side and passing only scalars across
# the boundary removes that class of bug.
#
# Set `clayMeasureProc` before `clayBegin` so text layout uses the same font
# your renderer draws with. The caller owns the renderer: `clayCommands`
# returns the draw list in order.

import std/os

const clayDir = currentSourcePath().parentDir.parentDir / "vendor"
{.passc: "-I\"" & clayDir & "\"".}
{.compile: clayDir / "clay_shim.c".}

# Ordinals as declared in clay.h. Passed straight through the shim.
const
  clayFit* = 0
  clayGrow* = 1
  clayPercent* = 2
  clayFixed* = 3

  clayRow* = 0
  clayCol* = 1

  clayAlignLeft* = 0
  clayAlignRight* = 1
  clayAlignCenter* = 2
  clayAlignTop* = 0
  clayAlignBottom* = 1
  clayAlignCenterY* = 2

  clayAttachLeftTop* = 0
  clayAttachLeftBottom* = 2
  clayAttachCenterTop* = 3
  clayAttachCenterBottom* = 5

  clayTextLeft* = 0
  clayTextCenter* = 1
  clayTextRight* = 2

  clayCmdNone* = 0
  clayCmdRectangle* = 1
  clayCmdBorder* = 2
  clayCmdText* = 3
  clayCmdImage* = 4
  clayCmdScissorStart* = 5
  clayCmdScissorEnd* = 6
  clayCmdOverlayColorStart* = 7
  clayCmdOverlayColorEnd* = 8
  clayCmdCustom* = 9

  clayWrapWords* = 0
  clayWrapNewlines* = 1
  clayWrapNone* = 2

type
  ClayRect* = object
    x*, y*, w*, h*: float
    found*: bool

  ClayCmd* = object
    kind*: int
    rect*: ClayRect
    ## 0xRRGGBBAA, as Clay reports it (channels 0-255).
    color*: uint32
    radius*: float
    text*: string
    fontSize*: int
    textAlign*: int
    imageData*: uint
    userData*: uint
    id*: uint32
    zIndex*: int
    overlayColor*: uint32
    clipHorizontal*, clipVertical*: bool
    fontId*, letterSpacing*, lineHeight*: int
    borderLeft*, borderRight*, borderTop*, borderBottom*: int

proc dzClayInit(width, height: cfloat) {.importc: "dz_clay_init", cdecl.}
proc dzClayResize(width, height: cfloat) {.importc: "dz_clay_resize", cdecl.}
proc dzClayOpen(
  id: cstring,
  direction: cint,
  wType: cint,
  wValue: cfloat,
  hType: cint,
  hValue: cfloat,
  padX, padY, gap: cfloat,
  alignX, alignY: cint,
  bg: cuint,
  radius: cfloat,
  borderWidth: cint,
  borderColor: cuint,
  userData: culong,
) {.importc: "dz_clay_open", cdecl.}

proc dzClayClose() {.importc: "dz_clay_close", cdecl.}
proc dzClayOpenBg(rgba: cuint) {.importc: "dz_clay_open_bg", cdecl.}
proc dzClayText(
  chars: cstring, length: cint, fontSize: cint, color: cuint, align: cint
) {.importc: "dz_clay_text", cdecl.}

proc dzClayBegin(
  mouseX, mouseY: cfloat, mouseDown: cint
) {.importc: "dz_clay_begin", cdecl.}

proc dzClayEnd() {.importc: "dz_clay_end", cdecl.}
proc dzClayRect(
  id: cstring, outRect: ptr array[4, cfloat]
): cint {.importc: "dz_clay_rect", cdecl.}

proc dzClayHovered(id: cstring): cint {.importc: "dz_clay_hovered", cdecl.}
proc dzClayCmdCount(): cint {.importc: "dz_clay_cmd_count", cdecl.}
proc dzClayCmdType(i: cint): cint {.importc: "dz_clay_cmd_type", cdecl.}
proc dzClayCmdRect(
  i: cint, outRect: ptr array[4, cfloat]
): cint {.importc: "dz_clay_cmd_rect", cdecl.}

proc dzClayCmdColor(i: cint): cuint {.importc: "dz_clay_cmd_color", cdecl.}
proc dzClayCmdRadius(i: cint): cfloat {.importc: "dz_clay_cmd_radius", cdecl.}
proc dzClayCmdBorderWidth(
  i: cint, side: cint
): cint {.importc: "dz_clay_cmd_border_width", cdecl.}

proc dzClayCmdText(
  i: cint, outBuf: cstring, capacity: cint
): cint {.importc: "dz_clay_cmd_text", cdecl.}

proc dzClayCmdFontSize(i: cint): cint {.importc: "dz_clay_cmd_font_size", cdecl.}
proc dzClayCmdTextAlign(i: cint): cint {.importc: "dz_clay_cmd_text_align", cdecl.}
proc dzClayCmdImageData(i: cint): culong {.importc: "dz_clay_cmd_image_data", cdecl.}
proc dzClayCmdUserData(i: cint): culong {.importc: "dz_clay_cmd_user_data", cdecl.}
proc dzClayCmdId(i: cint): cuint {.importc: "dz_clay_cmd_id", cdecl.}
proc dzClayCmdZIndex(i: cint): cint {.importc: "dz_clay_cmd_zindex", cdecl.}
proc dzClayCmdOverlayColor(i: cint): cuint {.importc: "dz_clay_cmd_overlay_color", cdecl.}
proc dzClayCmdClipHorizontal(i: cint): cint {.importc: "dz_clay_cmd_clip_horizontal", cdecl.}
proc dzClayCmdClipVertical(i: cint): cint {.importc: "dz_clay_cmd_clip_vertical", cdecl.}
proc dzClayCmdFontId(i: cint): cint {.importc: "dz_clay_cmd_font_id", cdecl.}
proc dzClayCmdLetterSpacing(i: cint): cint {.importc: "dz_clay_cmd_letter_spacing", cdecl.}
proc dzClayCmdLineHeight(i: cint): cint {.importc: "dz_clay_cmd_line_height", cdecl.}
proc dzClaySetTextConfig(
  wrapMode, textAlign, fontId, letterSpacing, lineHeight: cint
) {.importc: "dz_clay_set_text_config", cdecl.}
proc dzClaySetNextConfig(
  clipH, clipV: cint, offX, offY, aspect: cfloat, imageData, customData: culong
) {.importc: "dz_clay_set_next_config", cdecl.}
proc dzClaySetQueryScrollOffset(enabled: cint) {.importc: "dz_clay_set_query_scroll_offset", cdecl.}
proc dzClaySetMaxElementCount(count: cint) {.importc: "dz_clay_set_max_element_count", cdecl.}
proc dzClayGetMaxElementCount(): cint {.importc: "dz_clay_get_max_element_count", cdecl.}
proc dzClaySetMaxTextWords(count: cint) {.importc: "dz_clay_set_max_text_words", cdecl.}
proc dzClayGetMaxTextWords(): cint {.importc: "dz_clay_get_max_text_words", cdecl.}
proc dzClayResetTextCache() {.importc: "dz_clay_reset_text_cache", cdecl.}
proc dzClaySetDebug(enabled: cint) {.importc: "dz_clay_set_debug", cdecl.}
proc dzClayGetDebug(): cint {.importc: "dz_clay_get_debug", cdecl.}
proc dzClaySetCulling(enabled: cint) {.importc: "dz_clay_set_culling", cdecl.}
proc dzClaySetExternalScroll(enabled: cint) {.importc: "dz_clay_set_external_scroll", cdecl.}
proc dzClayUpdateScroll(drag: cint, dx, dy, dt: cfloat) {.importc: "dz_clay_update_scroll", cdecl.}
proc dzClayScrollX(id: cstring): cfloat {.importc: "dz_clay_scroll_x", cdecl.}
proc dzClayScrollY(id: cstring): cfloat {.importc: "dz_clay_scroll_y", cdecl.}
proc dzClaySetScroll(id: cstring, x, y: cfloat) {.importc: "dz_clay_set_scroll", cdecl.}
proc dzClayScrollFound(id: cstring): cint {.importc: "dz_clay_scroll_found", cdecl.}
proc dzClayScrollDims(id: cstring, out4: ptr array[4, cfloat]) {.importc: "dz_clay_scroll_dims", cdecl.}
proc dzClayPointerX(): cfloat {.importc: "dz_clay_pointer_x", cdecl.}
proc dzClayPointerY(): cfloat {.importc: "dz_clay_pointer_y", cdecl.}
proc dzClayPointerDown(): cint {.importc: "dz_clay_pointer_down", cdecl.}
proc dzClayHoveredSelf(): cint {.importc: "dz_clay_hovered_self", cdecl.}
proc dzClayPointerOverCount(): cint {.importc: "dz_clay_pointer_over_count", cdecl.}
proc dzClayPointerOverId(i: cint): cuint {.importc: "dz_clay_pointer_over_id", cdecl.}
proc dzClayId(s: cstring): cuint {.importc: "dz_clay_id", cdecl.}
proc dzClayIdi(s: cstring, index: cuint): cuint {.importc: "dz_clay_idi", cdecl.}
proc dzClayOpenId(): cuint {.importc: "dz_clay_open_id", cdecl.}
proc dzClaySetNextFloating(
  parentId: cstring, offsetX, offsetY: cfloat, zIndex: cint, attachPoint: cint,
  elementAttachPoint: cint
) {.importc: "dz_clay_set_next_floating", cdecl.}

# Implemented here and called from C: the shim asks for the pixel width of a
# run of text so layout can measure it with the same font the renderer draws.
proc measureTextCb(
  text: cstring, length: cint, fontSize: cint
): float32 {.exportc: "clayNimMeasure", cdecl.}

## Width in pixels of `text` at `fontSize`, using the font your renderer
## draws with. Must be assigned before the first `clayBegin`.
var clayMeasureProc*: proc(text: string, fontSize: float32): float32

proc measureTextCb(text: cstring, length: cint, fontSize: cint): float32 =
  if clayMeasureProc.isNil or length <= 0:
    return 0.0
  var s = newString(length)
  copyMem(addr s[0], text, length)
  clayMeasureProc(s, float32(fontSize))

proc errorCb(kind: cint, text: cstring, length: cint) {.exportc: "clayNimError", cdecl.} =
  var s = newString(max(length, 0))
  if length > 0:
    copyMem(addr s[0], text, length)
  stderr.writeLine "[clay] error ", kind, ": ", s

proc clayColor*(hex: int, alpha = 255): cuint =
  ## 0xRRGGBB + 0..255 alpha -> Clay's 0xRRGGBBAA packed form.
  let r = (hex shr 16) and 0xFF
  let g = (hex shr 8) and 0xFF
  let b = hex and 0xFF
  cuint((r shl 24) or (g shl 16) or (b shl 8) or (alpha and 0xFF))

proc clayColorWhite*(alpha: int): cuint =
  clayColor(0xFFFFFF, alpha)

proc clayInit*(w, h: float) =
  dzClayInit(cfloat(w), cfloat(h))

proc clayResize*(w, h: float) =
  dzClayResize(cfloat(w), cfloat(h))

var clayTextKeepAlive: seq[string]

proc clayTextCount*(): int =
  ## Number of clayText calls in the last frame. A constant number means the
  ## layout is fixed-size; a growing one means something is leaking into it.
  clayTextKeepAlive.len

proc clayBegin*(w, h, mouseX, mouseY: float, mouseDown: bool) =
  ## Text is not copied by Clay: a Clay_String points into the caller's
  ## buffer until the layout is measured and painted. Hold one reference per
  ## string until the next frame's layout begins.
  clayTextKeepAlive.setLen 0
  clayResize(w, h)
  dzClayBegin(cfloat(mouseX), cfloat(mouseY), cint(mouseDown))

proc clayEnd*() =
  dzClayEnd()

type ClayBoxCfg* = object
  id*: string
  direction*: int
  wType*, hType*: int
  wValue*, hValue*: float
  padX*, padY*, gap*: float
  alignX*, alignY*: int
  bg*: int
  alpha*: int
  radius*: float
  borderWidth*: int
  borderColor*: int
  borderAlpha*: int
  isFloating*: bool
  parentId*: string
  offsetX*, offsetY*: float
  zIndex*: int
  attachPoint*: int
  elementAttachPoint*: int
  clipHorizontal*, clipVertical*: bool
  childOffsetX*, childOffsetY*: float
  aspect*: float
  imageData*, customData*: uint
  userData*: uint

proc clayBoxCfg*(
    id: string, w = (clayGrow, 0.0), h = (clayGrow, 0.0), direction = clayCol
): ClayBoxCfg =
  ClayBoxCfg(
    id: id,
    direction: direction,
    wType: w[0],
    wValue: w[1],
    hType: h[0],
    hValue: h[1],
    # A box with no background must emit alpha 0: Clay packs 0xRRGGBBAA and
    # our painter turns any alpha > 0 into a rect, so bg=0 with alpha=255
    # painted an opaque black full-screen rect over the world for every
    # layout container (menu.root, server/name boxes).
    alpha: 0,
    borderAlpha: 255,
    attachPoint: clayAttachLeftTop,
    zIndex: 10,
  )

proc withPad*(c: ClayBoxCfg, x, y: float): ClayBoxCfg =
  result = c
  result.padX = x
  result.padY = y

proc withGap*(c: ClayBoxCfg, gap: float): ClayBoxCfg =
  result = c
  result.gap = gap

proc withAlign*(c: ClayBoxCfg, alignX, alignY: int): ClayBoxCfg =
  result = c
  result.alignX = alignX
  result.alignY = alignY

proc withBg*(c: ClayBoxCfg, hex: int, alpha = 255): ClayBoxCfg =
  result = c
  result.bg = hex
  result.alpha = alpha

proc withRadius*(c: ClayBoxCfg, radius: float): ClayBoxCfg =
  result = c
  result.radius = radius

proc withBorder*(c: ClayBoxCfg, width: int, hex: int, alpha = 255): ClayBoxCfg =
  result = c
  result.borderWidth = width
  result.borderColor = hex
  result.borderAlpha = alpha

proc withDirection*(c: ClayBoxCfg, direction: int): ClayBoxCfg =
  result = c
  result.direction = direction

proc withClip*(c: ClayBoxCfg, horizontal = true, vertical = true,
               offsetX = 0.0, offsetY = 0.0): ClayBoxCfg =
  result = c
  result.clipHorizontal = horizontal
  result.clipVertical = vertical
  result.childOffsetX = offsetX
  result.childOffsetY = offsetY

proc withAspect*(c: ClayBoxCfg, ratio: float): ClayBoxCfg =
  result = c
  result.aspect = ratio

proc withImage*(c: ClayBoxCfg, data: uint): ClayBoxCfg =
  result = c
  result.imageData = data

proc withCustom*(c: ClayBoxCfg, data: uint): ClayBoxCfg =
  result = c
  result.customData = data

proc withUserData*(c: ClayBoxCfg, data: uint): ClayBoxCfg =
  result = c
  result.userData = data

proc asFloating*(
    c: ClayBoxCfg,
    parentId: string,
    offsetX, offsetY: float,
    attachPoint = clayAttachLeftTop,
    zIndex = 10,
  elementAttachPoint = clayAttachLeftTop,
): ClayBoxCfg =
  result = c
  result.isFloating = true
  result.parentId = parentId
  result.offsetX = offsetX
  result.offsetY = offsetY
  result.attachPoint = attachPoint
  result.zIndex = zIndex
  result.elementAttachPoint = elementAttachPoint

proc clayOpen*(c: ClayBoxCfg) =
  ## Open a box element. Close it with `clayClose`, or use the `clayBox`
  ## template which pairs the two.
  if c.clipHorizontal or c.clipVertical or c.childOffsetX != 0.0 or
     c.childOffsetY != 0.0 or c.aspect > 0.0 or c.imageData != 0 or
     c.customData != 0:
    dzClaySetNextConfig(
      cint(c.clipHorizontal), cint(c.clipVertical),
      cfloat(c.childOffsetX), cfloat(c.childOffsetY), cfloat(c.aspect),
      culong(c.imageData), culong(c.customData),
    )
  if c.isFloating:
    dzClaySetNextFloating(
      cstring(c.parentId),
      cfloat(c.offsetX),
      cfloat(c.offsetY),
      cint(c.zIndex),
      cint(c.attachPoint),
      cint(c.elementAttachPoint),
    )
  dzClayOpen(
    cstring(c.id),
    cint(c.direction),
    cint(c.wType),
    cfloat(c.wValue),
    cint(c.hType),
    cfloat(c.hValue),
    cfloat(c.padX),
    cfloat(c.padY),
    cfloat(c.gap),
    cint(c.alignX),
    cint(c.alignY),
    clayColor(c.bg, c.alpha),
    cfloat(c.radius),
    cint(c.borderWidth),
    clayColor(c.borderColor, c.borderAlpha),
    culong(c.userData),
  )

proc clayClose*() =
  dzClayClose()

proc clayOpenBg*(hex: int, alpha = 255) =
  ## Re-tint the element that was just opened, for hover/pressed states.
  dzClayOpenBg(clayColor(hex, alpha))

template clayBox*(c: ClayBoxCfg, body: untyped) =
  ## A box with children.
  clayOpen(c)
  body
  clayClose()

template clayLeaf*(c: ClayBoxCfg) =
  ## A box with no children.
  clayOpen(c)
  clayClose()

proc clayText*(
    s: string, fontSize: int, color: int, alpha = 255, align = clayTextLeft,
    wrapMode = clayWrapWords, fontId = 0, letterSpacing = 0, lineHeight = 0
) =
  if s.len == 0:
    return
  if wrapMode != clayWrapWords or fontId != 0 or letterSpacing != 0 or lineHeight != 0:
    dzClaySetTextConfig(cint(wrapMode), cint(align), cint(fontId),
                        cint(letterSpacing), cint(lineHeight))
  clayTextKeepAlive.add s
  # Hand Clay the kept copy, not the caller's temporary.
  let kept = clayTextKeepAlive.high
  dzClayText(
    cstring(clayTextKeepAlive[kept]), cint(clayTextKeepAlive[kept].len), cint(fontSize),
    clayColor(color, alpha), cint(align)
  )

proc clayRect*(id: string): ClayRect =
  ## Bounds of an element from the last completed layout. `found` is false
  ## when no element with that id was declared.
  var out4: array[4, cfloat]
  let ok = dzClayRect(cstring(id), addr out4)
  if ok == 0:
    return ClayRect(found: false)
  ClayRect(
    x: float(out4[0]),
    y: float(out4[1]),
    w: float(out4[2]),
    h: float(out4[3]),
    found: true,
  )

proc clayHovered*(id: string): bool =
  dzClayHovered(cstring(id)) != 0

proc clayCommands*(): seq[ClayCmd] =
  ## The render commands of the last completed layout, in draw order.
  result = @[]
  let n = int(dzClayCmdCount())
  if n <= 0:
    return
  result.setLen n
  var out4: array[4, cfloat]
  var buf = newString(512)
  for i in 0 ..< n:
    var cmd: ClayCmd
    cmd.kind = int(dzClayCmdType(cint(i)))
    if dzClayCmdRect(cint(i), addr out4) != 0:
      cmd.rect = ClayRect(
        x: float(out4[0]),
        y: float(out4[1]),
        w: float(out4[2]),
        h: float(out4[3]),
        found: true,
      )
    cmd.color = uint32(dzClayCmdColor(cint(i)))
    cmd.radius = float(dzClayCmdRadius(cint(i)))
    case cmd.kind
    of clayCmdText:
      let len = int(dzClayCmdText(cint(i), cstring(buf), cint(buf.len)))
      if len > 0:
        cmd.text = buf[0 ..< len]
      cmd.fontSize = int(dzClayCmdFontSize(cint(i)))
      cmd.textAlign = int(dzClayCmdTextAlign(cint(i)))
      cmd.fontId = int(dzClayCmdFontId(cint(i)))
      cmd.letterSpacing = int(dzClayCmdLetterSpacing(cint(i)))
      cmd.lineHeight = int(dzClayCmdLineHeight(cint(i)))
    of clayCmdImage:
      cmd.imageData = uint(dzClayCmdImageData(cint(i)))
    of clayCmdBorder:
      cmd.borderLeft = int(dzClayCmdBorderWidth(cint(i), 0))
      cmd.borderRight = int(dzClayCmdBorderWidth(cint(i), 1))
      cmd.borderTop = int(dzClayCmdBorderWidth(cint(i), 2))
      cmd.borderBottom = int(dzClayCmdBorderWidth(cint(i), 3))
    of clayCmdOverlayColorStart:
      cmd.overlayColor = uint32(dzClayCmdOverlayColor(cint(i)))
    of clayCmdScissorStart, clayCmdScissorEnd:
      cmd.clipHorizontal = dzClayCmdClipHorizontal(cint(i)) != 0
      cmd.clipVertical = dzClayCmdClipVertical(cint(i)) != 0
    else:
      discard
    cmd.userData = uint(dzClayCmdUserData(cint(i)))
    cmd.id = uint32(dzClayCmdId(cint(i)))
    cmd.zIndex = int(dzClayCmdZIndex(cint(i)))
    result[i] = cmd

proc clayChannel*(packed: uint32, shift: int): int =
  ## Extract one 0..255 channel from a packed 0xRRGGBBAA colour.
  int((packed shr shift) and 0xFF'u32)

proc clayRgb*(packed: uint32): int =
  ## Packed 0xRRGGBBAA -> 0xRRGGBB.
  let r = (packed shr 24) and 0xFF'u32
  let g = (packed shr 16) and 0xFF'u32
  let b = (packed shr 8) and 0xFF'u32
  int((r shl 16) or (g shl 8) or b)

proc clayAlpha*(packed: uint32): float =
  float((packed and 0xFF'u32)) / 255.0

# ---------- scroll containers, pointer state, configuration ----------

var clayQueryScrollOffsetProc*: proc(elementId: uint32): (float32, float32)
proc queryScrollCb(elementId: uint32): (cfloat, cfloat) {.exportc: "clayNimScrollOffset", cdecl.} =
  if clayQueryScrollOffsetProc.isNil:
    return (0.0'f32, 0.0'f32)
  let p = clayQueryScrollOffsetProc(elementId)
  (cfloat(p[0]), cfloat(p[1]))

proc claySetQueryScrollOffset*(enabled: bool) =
  ## Enable Clay's external scroll-offset callback (`clayQueryScrollOffsetProc`).
  dzClaySetQueryScrollOffset(cint(enabled))

type ClayScroll* = object
  found*: bool
  x*, y*: float
  containerW*, containerH*, contentW*, contentH*: float

proc clayScroll*(id: string): ClayScroll =
  var out4: array[4, cfloat]
  dzClayScrollDims(cstring(id), addr out4)
  ClayScroll(
    found: dzClayScrollFound(cstring(id)) != 0,
    x: float(dzClayScrollX(cstring(id))),
    y: float(dzClayScrollY(cstring(id))),
    containerW: float(out4[0]), containerH: float(out4[1]),
    contentW: float(out4[2]), contentH: float(out4[3]),
  )

proc claySetScroll*(id: string, x, y: float) =
  dzClaySetScroll(cstring(id), cfloat(x), cfloat(y))

proc clayUpdateScroll*(drag: bool, dx, dy, dt: float) =
  dzClayUpdateScroll(cint(drag), cfloat(dx), cfloat(dy), cfloat(dt))

proc clayPointer*(): (float, float, bool) =
  (float(dzClayPointerX()), float(dzClayPointerY()), dzClayPointerDown() != 0)

proc clayHoveredSelf*(): bool = dzClayHoveredSelf() != 0

proc clayPointerOverIds*(): seq[uint32] =
  let n = int(dzClayPointerOverCount())
  result = newSeqOfCap[uint32](n)
  for i in 0 ..< n:
    result.add uint32(dzClayPointerOverId(cint(i)))

proc clayId*(s: string): uint32 = uint32(dzClayId(cstring(s)))
proc clayIdi*(s: string, index: uint32): uint32 =
  uint32(dzClayIdi(cstring(s), cuint(index)))
proc clayOpenId*(): uint32 = uint32(dzClayOpenId())

proc claySetMaxElements*(count: int) = dzClaySetMaxElementCount(cint(count))
proc clayMaxElements*(): int = int(dzClayGetMaxElementCount())
proc claySetMaxTextWords*(count: int) = dzClaySetMaxTextWords(cint(count))
proc clayMaxTextWords*(): int = int(dzClayGetMaxTextWords())
proc clayResetTextCache*() = dzClayResetTextCache()
proc claySetDebug*(enabled: bool) = dzClaySetDebug(cint(enabled))
proc clayDebug*(): bool = dzClayGetDebug() != 0
proc claySetCulling*(enabled: bool) = dzClaySetCulling(cint(enabled))
proc claySetExternalScroll*(enabled: bool) = dzClaySetExternalScroll(cint(enabled))
