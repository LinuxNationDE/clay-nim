## Minimal clay-nim example: lay out a card, print the commands and bounds.
import ../clay

clayMeasureProc = proc(text: string, fontSize: float32): float32 =
  float32(text.len) * fontSize * 0.6'f32

clayInit(800, 600)
clayBegin(800, 600, 0, 0, false)

clayBox clayBoxCfg("root", w = (clayGrow, 0.0), h = (clayGrow, 0.0)).withPad(16, 16):
  clayBox clayBoxCfg("card", w = (clayGrow, 0.0), h = (clayFixed, 80.0)).withBg(0x203040).withRadius(8):
    clayText("Hello from clay-nim", 18, 0xFFFFFF)
  clayLeaf clayBoxCfg("button", w = (clayFixed, 120.0), h = (clayFixed, 32.0)).withBg(0x3A7BD5).withRadius(4)

clayEnd()

echo "card bounds: ", clayRect("card")
echo "button bounds: ", clayRect("button")
echo "commands: ", clayCommands().len
for cmd in clayCommands():
  case cmd.kind
  of clayCmdText:
    echo "  text: ", cmd.text, " at ", cmd.rect.x, ",", cmd.rect.y
  of clayCmdRectangle:
    echo "  rect: ", cmd.rect.x, ",", cmd.rect.y, " ", cmd.rect.w, "x", cmd.rect.h
  else:
    discard
