// Thin C shim over Clay (vendor/clay.h) for clay-nim.
//
// WHY A SHIM
// Clay's public structs (Clay_ElementDeclaration and friends) are large and
// their field order is load-bearing ABI. Mirroring them in Nim by hand is
// how a third-party binding ended up mapping CLAY_ALIGN_X_CENTER onto the
// C value for CLAY_ALIGN_X_RIGHT (the C enum is LEFT, RIGHT, CENTER; the
// Nim enum had LEFT, CENTER, RIGHT), so a centred card rendered flush right.
// Keeping every Clay struct on the C side and passing only scalars across
// the boundary makes that class of mismatch impossible.
//
// The Nim side declares the colour as packed 0xRRGGBBAA, the sizing type as
// 0 fit / 1 grow / 2 percent / 3 fixed, and the alignment as the C ordinals.

#define CLAY_IMPLEMENTATION
#include "clay.h"

#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#define CLAYNIM_MAX_ELEMENTS 1024

static uint8_t* clayMemory = NULL;
static Clay_Context* clayContext = NULL;
static Clay_RenderCommandArray lastCommands;
static int pendingFloating = 0;
static Clay_FloatingElementConfig pendingFloatConfig;
// The declaration of the element most recently opened, so hover can change
// its background after Clay's pointer state has been consulted.
static Clay_ElementDeclaration openDecl;
static int hasOpenDecl = 0;
static Clay_ElementDeclaration pendingConfig;
static int hasPendingConfig = 0;
static Clay_TextElementConfig openTextCfg;
static float dzWidth = 0.0f, dzHeight = 0.0f;
static int dzPendingMaxElements = CLAYNIM_MAX_ELEMENTS;
static int dzPendingMaxTextWords = CLAYNIM_MAX_ELEMENTS * 2;
static int dzPendingDebug = 0, dzPendingCulling = 0, dzPendingExternalScroll = 0;

// Implemented in Nim (src/clay.nim): called for every error Clay reports.
extern void clayNimError(int type, const char* chars, int length);

// Implemented in Nim (src/clay.nim): width of `chars` at `fontSize`
// in the same font the renderer draws with, so layout and paint agree.
extern float clayNimMeasure(const char* chars, int length, int fontSize);

static Clay_Color dzColor(unsigned int rgba) {
  Clay_Color c;
  c.r = (float)((rgba >> 24) & 0xFFu);
  c.g = (float)((rgba >> 16) & 0xFFu);
  c.b = (float)((rgba >> 8) & 0xFFu);
  c.a = (float)(rgba & 0xFFu);
  return c;
}

static Clay_String dzString(const char* s) {
  Clay_String out;
  out.isStaticallyAllocated = false;
  out.length = s ? (int32_t)strlen(s) : 0;
  out.chars = s ? s : "";
  return out;
}

static Clay_SizingAxis dzSizing(int type, float value) {
  Clay_SizingAxis axis;
  memset(&axis, 0, sizeof(axis));
  axis.type = (Clay__SizingType)type;
  if (type == CLAY__SIZING_TYPE_PERCENT) {
    axis.size.percent = value;
  } else if (type == CLAY__SIZING_TYPE_FIXED) {
    axis.size.minMax.min = value;
    axis.size.minMax.max = value;
  }
  // FIT and GROW both leave min/max at 0 (Clay's own macros do the same).
  return axis;
}

static Clay_Dimensions dzMeasureCb(
    Clay_StringSlice text, Clay_TextElementConfig* config, void* userData) {
  (void)userData;
  Clay_Dimensions dims;
  dims.width = clayNimMeasure(text.chars, text.length, (int)config->fontSize);
  dims.height = (float)config->fontSize;
  return dims;
}

static void dzErrorCb(Clay_ErrorData data) {
  clayNimError((int)data.errorType, data.errorText.chars, (int)data.errorText.length);
}

#define CLAYNIM_ARENA_BYTES (16u * 1024u * 1024u)

static Clay_Context* dz_clay_make_context(float width, float height) {
  Clay_SetCurrentContext(NULL);
  clayContext = NULL;
  uint32_t minSize = Clay_MinMemorySize();
  size_t size = (size_t)(minSize > CLAYNIM_ARENA_BYTES ? minSize : CLAYNIM_ARENA_BYTES);
  free(clayMemory);
  clayMemory = (uint8_t*)calloc(1, size);
  Clay_Arena arena = Clay_CreateArenaWithCapacityAndMemory(size, clayMemory);
  Clay_ErrorHandler handler;
  handler.errorHandlerFunction = dzErrorCb;
  handler.userData = NULL;
  clayContext = Clay_Initialize(arena, (Clay_Dimensions){ width, height }, handler);
  Clay_SetMeasureTextFunction(dzMeasureCb, NULL);
  return clayContext;
}

void dz_clay_init(float width, float height) {
  dzWidth = width; dzHeight = height;
  if (clayContext != NULL) {
    Clay_SetLayoutDimensions((Clay_Dimensions){ width, height });
    return;
  }
  Clay_SetMaxElementCount(dzPendingMaxElements);
  dz_clay_make_context(width, height);
  Clay_SetMaxElementCount(dzPendingMaxElements);
  Clay_SetMaxMeasureTextCacheWordCount(dzPendingMaxTextWords);
  Clay_SetDebugModeEnabled(dzPendingDebug != 0);
  Clay_SetCullingEnabled(dzPendingCulling != 0);
  Clay_SetExternalScrollHandlingEnabled(dzPendingExternalScroll != 0);
}

// Configures the NEXT opened element as floating, attached to `parentId`
// (empty string = plain floating parent). `attachPoint` is the C ordinal of
// Clay_FloatingAttachPointType.
void dz_clay_set_next_floating(
    const char* parentId, float offsetX, float offsetY, int zIndex, int attachPoint,
    int elementAttachPoint) {
  memset(&pendingFloatConfig, 0, sizeof(pendingFloatConfig));
  pendingFloatConfig.offset = (Clay_Vector2){ offsetX, offsetY };
  pendingFloatConfig.zIndex = (int16_t)zIndex;
  pendingFloatConfig.attachPoints.element = (Clay_FloatingAttachPointType)elementAttachPoint;
  pendingFloatConfig.attachPoints.parent = (Clay_FloatingAttachPointType)attachPoint;
  // PASSTHROUGH keeps every element reachable by pointer state queries
  // even while a floating element is open.
  pendingFloatConfig.pointerCaptureMode = CLAY_POINTER_CAPTURE_MODE_PASSTHROUGH;
  pendingFloatConfig.clipTo = CLAY_CLIP_TO_NONE;
  if (parentId != NULL && parentId[0] != '\0') {
    pendingFloatConfig.attachTo = CLAY_ATTACH_TO_ELEMENT_WITH_ID;
    pendingFloatConfig.parentId = Clay_GetElementId(dzString(parentId)).id;
  } else {
    pendingFloatConfig.attachTo = CLAY_ATTACH_TO_ROOT;
  }
  pendingFloating = 1;
}

void dz_clay_open(
    const char* id, int direction, int wType, float wValue, int hType, float hValue,
    float padX, float padY, float gap, int alignX, int alignY, unsigned int bg,
    float radius, int borderWidth, unsigned int borderColor, unsigned long userData) {
  Clay_ElementDeclaration decl;
  memset(&decl, 0, sizeof(decl));
  decl.layout.sizing.width = dzSizing(wType, wValue);
  decl.layout.sizing.height = dzSizing(hType, hValue);
  decl.layout.padding = (Clay_Padding){
    (uint16_t)padX, (uint16_t)padX, (uint16_t)padY, (uint16_t)padY
  };
  decl.layout.childGap = (uint16_t)gap;
  decl.layout.layoutDirection = (Clay_LayoutDirection)direction;
  decl.layout.childAlignment = (Clay_ChildAlignment){
    (Clay_LayoutAlignmentX)alignX, (Clay_LayoutAlignmentY)alignY
  };
  decl.backgroundColor = dzColor(bg);
  decl.cornerRadius = (Clay_CornerRadius){ radius, radius, radius, radius };
  if (borderWidth > 0) {
    decl.border.color = dzColor(borderColor);
    decl.border.width = (Clay_BorderWidth){
      (uint16_t)borderWidth, (uint16_t)borderWidth, (uint16_t)borderWidth,
      (uint16_t)borderWidth, 0
    };
  }
  decl.userData = (void*)(uintptr_t)userData;
  if (hasPendingConfig) {
    decl.clip = pendingConfig.clip;
    decl.aspectRatio = pendingConfig.aspectRatio;
    decl.image = pendingConfig.image;
    decl.custom = pendingConfig.custom;
    hasPendingConfig = 0;
  }
  if (pendingFloating) {
    decl.floating = pendingFloatConfig;
    pendingFloating = 0;
  }
  Clay__OpenElementWithId(Clay_GetElementId(dzString(id)));
  Clay__ConfigureOpenElement(decl);
  openDecl = decl;
  hasOpenDecl = 1;
}

void dz_clay_close(void) {
  hasOpenDecl = 0;
  Clay__CloseElement();
}

// Re-configures the open element with a different background, for hover states.
void dz_clay_open_bg(unsigned int rgba) {
  if (!hasOpenDecl) return;
  openDecl.backgroundColor = dzColor(rgba);
  Clay__ConfigureOpenElement(openDecl);
}

void dz_clay_text(const char* chars, int length, int fontSize, unsigned int color, int align) {
  Clay_TextElementConfig cfg = openTextCfg;
  cfg.textColor = dzColor(color);
  cfg.fontSize = (uint16_t)fontSize;
  if (openTextCfg.wrapMode == CLAY_TEXT_WRAP_WORDS) {
    cfg.textAlignment = (Clay_TextAlignment)align;
  }
  memset(&openTextCfg, 0, sizeof(openTextCfg));
  Clay_String str;
  str.isStaticallyAllocated = false;
  str.length = (int32_t)length;
  str.chars = chars;
  Clay__OpenTextElement(str, cfg);
}

void dz_clay_begin(float mouseX, float mouseY, int mouseDown) {
  if (clayContext == NULL) return;
  Clay_SetPointerState((Clay_Vector2){ mouseX, mouseY }, mouseDown != 0);
  Clay_BeginLayout();
}

void dz_clay_end(void) {
  if (clayContext == NULL) return;
  lastCommands = Clay_EndLayout(0.0f);
}

int dz_clay_rect(const char* id, float* out) {
  Clay_ElementData data = Clay_GetElementData(Clay_GetElementId(dzString(id)));
  if (!data.found) return 0;
  out[0] = data.boundingBox.x;
  out[1] = data.boundingBox.y;
  out[2] = data.boundingBox.width;
  out[3] = data.boundingBox.height;
  return 1;
}

int dz_clay_hovered(const char* id) {
  return Clay_PointerOver(Clay_GetElementId(dzString(id))) ? 1 : 0;
}

int dz_clay_cmd_count(void) {
  return lastCommands.length;
}

int dz_clay_cmd_type(int i) {
  Clay_RenderCommand* c = Clay_RenderCommandArray_Get(&lastCommands, i);
  if (c == NULL) return 0;
  return (int)c->commandType;
}

int dz_clay_cmd_rect(int i, float* out) {
  Clay_RenderCommand* c = Clay_RenderCommandArray_Get(&lastCommands, i);
  if (c == NULL) return 0;
  out[0] = c->boundingBox.x;
  out[1] = c->boundingBox.y;
  out[2] = c->boundingBox.width;
  out[3] = c->boundingBox.height;
  return 1;
}

unsigned int dz_clay_cmd_color(int i) {
  Clay_RenderCommand* c = Clay_RenderCommandArray_Get(&lastCommands, i);
  if (c == NULL) return 0;
  Clay_Color col;
  if (c->commandType == CLAY_RENDER_COMMAND_TYPE_RECTANGLE) {
    col = c->renderData.rectangle.backgroundColor;
  } else if (c->commandType == CLAY_RENDER_COMMAND_TYPE_BORDER) {
    col = c->renderData.border.color;
  } else if (c->commandType == CLAY_RENDER_COMMAND_TYPE_TEXT) {
    col = c->renderData.text.textColor;
  } else {
    return 0;
  }
  unsigned int r = (unsigned int)(col.r + 0.5f) & 0xFFu;
  unsigned int g = (unsigned int)(col.g + 0.5f) & 0xFFu;
  unsigned int b = (unsigned int)(col.b + 0.5f) & 0xFFu;
  unsigned int a = (unsigned int)(col.a + 0.5f) & 0xFFu;
  return (r << 24) | (g << 16) | (b << 8) | a;
}

float dz_clay_cmd_radius(int i) {
  Clay_RenderCommand* c = Clay_RenderCommandArray_Get(&lastCommands, i);
  if (c == NULL) return 0.0f;
  if (c->commandType == CLAY_RENDER_COMMAND_TYPE_RECTANGLE) {
    return c->renderData.rectangle.cornerRadius.topLeft;
  }
  if (c->commandType == CLAY_RENDER_COMMAND_TYPE_BORDER) {
    return c->renderData.border.cornerRadius.topLeft;
  }
  return 0.0f;
}

int dz_clay_cmd_border_width(int i, int side) {
  Clay_RenderCommand* c = Clay_RenderCommandArray_Get(&lastCommands, i);
  if (c == NULL || c->commandType != CLAY_RENDER_COMMAND_TYPE_BORDER) return 0;
  const Clay_BorderWidth* w = &c->renderData.border.width;
  switch (side) {
    case 0: return (int)w->left;
    case 1: return (int)w->right;
    case 2: return (int)w->top;
    default: return (int)w->bottom;
  }
}

int dz_clay_cmd_text(int i, char* out, int capacity) {
  Clay_RenderCommand* c = Clay_RenderCommandArray_Get(&lastCommands, i);
  if (c == NULL || c->commandType != CLAY_RENDER_COMMAND_TYPE_TEXT) return 0;
  int len = (int)c->renderData.text.stringContents.length;
  if (len > capacity) len = capacity;
  memcpy(out, c->renderData.text.stringContents.chars, (size_t)len);
  return len;
}

int dz_clay_cmd_font_size(int i) {
  Clay_RenderCommand* c = Clay_RenderCommandArray_Get(&lastCommands, i);
  if (c == NULL || c->commandType != CLAY_RENDER_COMMAND_TYPE_TEXT) return 0;
  return (int)c->renderData.text.fontSize;
}

int dz_clay_cmd_text_align(int i) {
  Clay_RenderCommand* c = Clay_RenderCommandArray_Get(&lastCommands, i);
  if (c == NULL || c->commandType != CLAY_RENDER_COMMAND_TYPE_TEXT) return 0;
  return 0;
}

unsigned long dz_clay_cmd_image_data(int i) {
  Clay_RenderCommand* c = Clay_RenderCommandArray_Get(&lastCommands, i);
  if (c == NULL || c->commandType != CLAY_RENDER_COMMAND_TYPE_IMAGE) return 0;
  return (unsigned long)(uintptr_t)c->renderData.image.imageData;
}

// ---------- full v0.14 API, scalar boundary ----------

// Optional scroll offset query, implemented in Nim when set.
extern Clay_Vector2 clayNimScrollOffset(uint32_t elementId);
static Clay_Vector2 dzQueryScrollCb(uint32_t elementId, void* userData) {
  (void)userData;
  return clayNimScrollOffset(elementId);
}

void dz_clay_set_query_scroll_offset(int enabled) {
  Clay_SetQueryScrollOffsetFunction(enabled ? dzQueryScrollCb : NULL, NULL);
}

void dz_clay_resize(float width, float height) {
  dzWidth = width; dzHeight = height;
  if (clayContext == NULL) return;
  Clay_SetLayoutDimensions((Clay_Dimensions){ width, height });
}

void dz_clay_set_max_element_count(int count) {
  dzPendingMaxElements = count;
  if (clayContext == NULL) return;
  Clay_SetMaxElementCount(count);
  if (count > CLAYNIM_MAX_ELEMENTS) {
    dz_clay_make_context(dzWidth, dzHeight);
    Clay_SetMaxElementCount(count);
    Clay_SetMaxMeasureTextCacheWordCount(dzPendingMaxTextWords);
    Clay_SetDebugModeEnabled(dzPendingDebug != 0);
    Clay_SetCullingEnabled(dzPendingCulling != 0);
    Clay_SetExternalScrollHandlingEnabled(dzPendingExternalScroll != 0);
  }
}
int dz_clay_get_max_element_count(void) {
  return clayContext ? Clay_GetMaxElementCount() : dzPendingMaxElements;
}
void dz_clay_set_max_text_words(int count) {
  dzPendingMaxTextWords = count;
  if (clayContext) Clay_SetMaxMeasureTextCacheWordCount(count);
}
int dz_clay_get_max_text_words(void) {
  return clayContext ? Clay_GetMaxMeasureTextCacheWordCount() : dzPendingMaxTextWords;
}
void dz_clay_reset_text_cache(void) { if (clayContext) Clay_ResetMeasureTextCache(); }
void dz_clay_set_debug(int enabled) {
  dzPendingDebug = enabled;
  if (clayContext) Clay_SetDebugModeEnabled(enabled != 0);
}
int dz_clay_get_debug(void) { return clayContext ? (Clay_IsDebugModeEnabled() ? 1 : 0) : (dzPendingDebug ? 1 : 0); }
void dz_clay_set_culling(int enabled) {
  dzPendingCulling = enabled;
  if (clayContext) Clay_SetCullingEnabled(enabled != 0);
}
void dz_clay_set_external_scroll(int enabled) {
  dzPendingExternalScroll = enabled;
  if (clayContext) Clay_SetExternalScrollHandlingEnabled(enabled != 0);
}
void dz_clay_update_scroll(int drag, float dx, float dy, float dt) {
  Clay_UpdateScrollContainers(drag != 0, (Clay_Vector2){ dx, dy }, dt);
}

float dz_clay_scroll_x(const char* id) {
  Clay_ScrollContainerData d = Clay_GetScrollContainerData(Clay_GetElementId(dzString(id)));
  return d.scrollPosition ? d.scrollPosition->x : 0.0f;
}
float dz_clay_scroll_y(const char* id) {
  Clay_ScrollContainerData d = Clay_GetScrollContainerData(Clay_GetElementId(dzString(id)));
  return d.scrollPosition ? d.scrollPosition->y : 0.0f;
}
void dz_clay_set_scroll(const char* id, float x, float y) {
  Clay_ScrollContainerData d = Clay_GetScrollContainerData(Clay_GetElementId(dzString(id)));
  if (d.scrollPosition) { d.scrollPosition->x = x; d.scrollPosition->y = y; }
}
int dz_clay_scroll_found(const char* id) {
  return Clay_GetScrollContainerData(Clay_GetElementId(dzString(id))).found ? 1 : 0;
}
void dz_clay_scroll_dims(const char* id, float* out4) {
  Clay_ScrollContainerData d = Clay_GetScrollContainerData(Clay_GetElementId(dzString(id)));
  out4[0] = d.scrollContainerDimensions.width;
  out4[1] = d.scrollContainerDimensions.height;
  out4[2] = d.contentDimensions.width;
  out4[3] = d.contentDimensions.height;
}

// Pointer state and hover IDs.
float dz_clay_pointer_x(void) { return Clay_GetPointerState().position.x; }
float dz_clay_pointer_y(void) { return Clay_GetPointerState().position.y; }
int dz_clay_pointer_down(void) {
  Clay_PointerDataInteractionState s = Clay_GetPointerState().state;
  return (s == CLAY_POINTER_DATA_PRESSED_THIS_FRAME || s == CLAY_POINTER_DATA_PRESSED) ? 1 : 0;
}
int dz_clay_hovered_self(void) { return Clay_Hovered() ? 1 : 0; }
int dz_clay_pointer_over_count(void) { return Clay_GetPointerOverIds().length; }
unsigned int dz_clay_pointer_over_id(int i) {
  Clay_ElementIdArray a = Clay_GetPointerOverIds();
  if (i < 0 || i >= a.length) return 0;
  return Clay_ElementIdArray_Get(&a, i)->id;
}

// Element ID hashing (exposed for indexed / local IDs).
unsigned int dz_clay_id(const char* s) { return Clay_GetElementId(dzString(s)).id; }
unsigned int dz_clay_idi(const char* s, unsigned int index) {
  return Clay_GetElementIdWithIndex(dzString(s), index).id;
}
unsigned int dz_clay_open_id(void) { return Clay_GetOpenElementId(); }

// Configures the NEXT opened element with clip / aspect / image / custom.
void dz_clay_set_next_config(
    int clipH, int clipV, float offsetX, float offsetY,
    float aspect,
    unsigned long imageData,
    unsigned long customData) {
  memset(&pendingConfig, 0, sizeof(pendingConfig));
  hasPendingConfig = 1;
  if (clipH || clipV || offsetX != 0.0f || offsetY != 0.0f) {
    pendingConfig.clip.horizontal = clipH != 0;
    pendingConfig.clip.vertical = clipV != 0;
    pendingConfig.clip.childOffset = (Clay_Vector2){ offsetX, offsetY };
  }
  if (aspect > 0.0f) pendingConfig.aspectRatio.aspectRatio = aspect;
  if (imageData != 0) pendingConfig.image.imageData = (void*)(uintptr_t)imageData;
  if (customData != 0) {
    pendingConfig.custom.customData = (void*)(uintptr_t)customData;
  }
}

// Text config is set for the next dz_clay_text call.
void dz_clay_set_text_config(
    int wrapMode, int textAlign, int fontId, int letterSpacing, int lineHeight) {
  memset(&openTextCfg, 0, sizeof(openTextCfg));
  openTextCfg.wrapMode = (Clay_TextElementConfigWrapMode)wrapMode;
  openTextCfg.textAlignment = (Clay_TextAlignment)textAlign;
  openTextCfg.fontId = (uint16_t)fontId;
  openTextCfg.letterSpacing = (uint16_t)letterSpacing;
  openTextCfg.lineHeight = (uint16_t)lineHeight;
}

// Additional render command fields.
unsigned long dz_clay_cmd_user_data(int i) {
  Clay_RenderCommand* c = Clay_RenderCommandArray_Get(&lastCommands, i);
  return c ? (unsigned long)(uintptr_t)c->userData : 0;
}
unsigned int dz_clay_cmd_id(int i) {
  Clay_RenderCommand* c = Clay_RenderCommandArray_Get(&lastCommands, i);
  return c ? c->id : 0;
}
int dz_clay_cmd_zindex(int i) {
  Clay_RenderCommand* c = Clay_RenderCommandArray_Get(&lastCommands, i);
  return c ? c->zIndex : 0;
}
unsigned int dz_clay_cmd_overlay_color(int i) {
  Clay_RenderCommand* c = Clay_RenderCommandArray_Get(&lastCommands, i);
  if (!c || c->commandType != CLAY_RENDER_COMMAND_TYPE_OVERLAY_COLOR_START) return 0;
  Clay_Color col = c->renderData.overlayColor.color;
  unsigned int r = (unsigned int)(col.r + 0.5f) & 0xFFu;
  unsigned int g = (unsigned int)(col.g + 0.5f) & 0xFFu;
  unsigned int b = (unsigned int)(col.b + 0.5f) & 0xFFu;
  unsigned int a = (unsigned int)(col.a + 0.5f) & 0xFFu;
  return (r << 24) | (g << 16) | (b << 8) | a;
}
int dz_clay_cmd_clip_horizontal(int i) {
  Clay_RenderCommand* c = Clay_RenderCommandArray_Get(&lastCommands, i);
  return (c && (c->commandType == CLAY_RENDER_COMMAND_TYPE_SCISSOR_START ||
                c->commandType == CLAY_RENDER_COMMAND_TYPE_SCISSOR_END)) &&
         c->renderData.clip.horizontal ? 1 : 0;
}
int dz_clay_cmd_clip_vertical(int i) {
  Clay_RenderCommand* c = Clay_RenderCommandArray_Get(&lastCommands, i);
  return (c && (c->commandType == CLAY_RENDER_COMMAND_TYPE_SCISSOR_START ||
                c->commandType == CLAY_RENDER_COMMAND_TYPE_SCISSOR_END)) &&
         c->renderData.clip.vertical ? 1 : 0;
}
int dz_clay_cmd_font_id(int i) {
  Clay_RenderCommand* c = Clay_RenderCommandArray_Get(&lastCommands, i);
  return (c && c->commandType == CLAY_RENDER_COMMAND_TYPE_TEXT) ? c->renderData.text.fontId : 0;
}
int dz_clay_cmd_letter_spacing(int i) {
  Clay_RenderCommand* c = Clay_RenderCommandArray_Get(&lastCommands, i);
  return (c && c->commandType == CLAY_RENDER_COMMAND_TYPE_TEXT) ? c->renderData.text.letterSpacing : 0;
}
int dz_clay_cmd_line_height(int i) {
  Clay_RenderCommand* c = Clay_RenderCommandArray_Get(&lastCommands, i);
  return (c && c->commandType == CLAY_RENDER_COMMAND_TYPE_TEXT) ? c->renderData.text.lineHeight : 0;
}
