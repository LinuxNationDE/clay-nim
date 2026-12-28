## Exercises every Clay v0.14 feature exposed by clay-nim.
import ../clay

clayMeasureProc = proc(text: string, fontSize: float32): float32 =
  float32(text.len) * fontSize * 0.6'f32

clayInit(400, 300)
claySetMaxElements(2048)
claySetMaxTextWords(4096)
claySetCulling(true)
claySetDebug(false)
doAssert clayMaxElements() == 2048
doAssert clayMaxTextWords() == 4096
doAssert not clayDebug()

clayUpdateScroll(true, 0, 10, 0.016)

clayBegin(400, 300, 50, 40, true)

clayBox clayBoxCfg("root", w = (clayGrow, 0.0), h = (clayGrow, 0.0)):
  clayBox clayBoxCfg("viewport", w = (clayFixed, 200.0), h = (clayFixed, 100.0))
      .withClip().withUserData(0x1234):
    clayBox clayBoxCfg("aspect", w = (clayFixed, 50.0), h = (clayGrow, 0.0))
        .withAspect(1.5).withImage(0xABCD):
      clayLeaf clayBoxCfg("custom", w = (clayFixed, 10.0), h = (clayFixed, 10.0))
          .withCustom(0x5555)
    clayText("Wrapped text with fontId", 14, 0xFFFFFF, wrapMode = clayWrapNone,
             fontId = 2, letterSpacing = 1, lineHeight = 20)
  clayLeaf clayBoxCfg("button", w = (clayFixed, 120.0), h = (clayFixed, 32.0))
      .withBg(0x3A7BD5)

clayEnd()

let viewport = clayRect("viewport")
doAssert viewport.found and viewport.w == 200.0 and viewport.h == 100.0

let sc = clayScroll("viewport")
doAssert sc.found
doAssert sc.containerW == 200.0 and sc.containerH == 100.0
claySetScroll("viewport", 0, 12)
doAssert clayScroll("viewport").y == 12.0

let ptrState = clayPointer()
doAssert ptrState[0] == 50.0 and ptrState[1] == 40.0 and ptrState[2]
doAssert clayId("button") != 0
doAssert clayIdi("button", 1) != clayIdi("button", 2)

let cmds = clayCommands()
var sawScissor = false
var sawCustom = false
var sawImage = false
var sawTextConfig = false
var sawUserData = false
for c in cmds:
  if c.kind == clayCmdScissorStart:
    doAssert c.clipHorizontal and c.clipVertical
    sawScissor = true
  elif c.kind == clayCmdCustom:
    sawCustom = true
  elif c.kind == clayCmdImage:
    doAssert c.imageData == 0xABCD
    sawImage = true
  elif c.kind == clayCmdText:
    if c.fontId == 2:
      doAssert c.letterSpacing == 1 and c.lineHeight == 20
      sawTextConfig = true
  if c.userData == 0x1234:
    sawUserData = true
doAssert sawScissor, "no SCISSOR_START command"
doAssert sawCustom, "no CUSTOM command"
doAssert sawImage, "no IMAGE command"
doAssert sawTextConfig, "no configured TEXT command"
doAssert sawUserData, "no userData on render command"

clayResetTextCache()
echo "coverage OK: ", cmds.len, " render commands"
