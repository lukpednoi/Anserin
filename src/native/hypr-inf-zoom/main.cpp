#include "CameraMath.hpp"

#include <hyprland/src/Compositor.hpp>
#include <hyprland/src/desktop/state/FocusState.hpp>
#include <hyprland/src/desktop/state/LayerState.hpp>
#include <hyprland/src/desktop/state/WindowState.hpp>
#include <hyprland/src/desktop/view/LayerSurface.hpp>
#include <hyprland/src/desktop/view/window/Window.hpp>
#include <hyprland/src/event/EventBus.hpp>
#include <hyprland/src/input/Keys.hpp>
#include <hyprland/src/ipc/s2/S2.hpp>
#include <hyprland/src/managers/fullscreen/FullscreenController.hpp>
#include <hyprland/src/managers/input/InputManager.hpp>
#include <hyprland/src/output/Monitor.hpp>
#include <hyprland/src/plugins/PluginAPI.hpp>
#include <hyprland/src/protocols/core/Compositor.hpp>
#include <hyprland/src/render/Context.hpp>
#include <hyprland/src/render/Renderer.hpp>
#include <hyprland/src/render/pass/BorderPassElement.hpp>
#include <hyprland/src/render/pass/RectPassElement.hpp>
#include <hyprland/src/render/pass/RendererHintsPassElement.hpp>
#include <hyprland/src/render/pass/ShadowPassElement.hpp>
#include <hyprland/src/render/pass/SurfacePassElement.hpp>
#include <hyprland/src/state/MonitorState.hpp>
#include <hyprland/src/workspace/HLWorkspace.hpp>

#include <chrono>
#include <cmath>
#include <cstdint>
#include <dlfcn.h>
#include <format>
#include <linux/input-event-codes.h>
#include <lua.hpp>
#include <string>
#include <unordered_map>
#include <vector>

using namespace AnserinInfZoom;

namespace {

inline HANDLE g_handle = nullptr;

using TOriginShouldRenderWin = bool (*)(void*, PHLWINDOW, PHLMONITOR, PHLWORKSPACE, Render::eSceneMode);
using TOriginShouldBlur0     = bool (*)(const void*);
using TOriginShouldBlur1     = bool (*)(const void*, const Render::SWindowRenderPresentation&);
using TOriginVisibleRegion   = CRegion (*)(CSurfacePassElement*, Render::CRenderContext&, bool&);
using TOriginDrawBorder      = void (*)(void*, Render::CRenderContext&, WP<CBorderPassElement>, const CRegion&);
using TOriginDrawShadow      = void (*)(void*, Render::CRenderContext&, WP<CShadowPassElement>, const CRegion&);

CFunctionHook*             g_hookShouldRenderWin = nullptr;
CFunctionHook*             g_hookShouldBlur0     = nullptr;
CFunctionHook*             g_hookShouldBlur1     = nullptr;
CFunctionHook*             g_hookVisibleRegion   = nullptr;
CFunctionHook*             g_hookDrawBorder      = nullptr;
CFunctionHook*             g_hookDrawShadow      = nullptr;
SP<IPC::Socket1::SCommand> g_hyprctlCmd;

std::vector<CHyprSignalListener>      g_listeners;

double nowMs() {
    using namespace std::chrono;
    return duration<double, std::milli>(steady_clock::now().time_since_epoch()).count();
}

struct WorkspaceCam {
    bool      infActive         = false;
    bool      zoomMode          = false; // true while zoomed/panned on canvas (<100%); false at normal 1:1
    int       settleFrames      = 0;     // full-damage settle frames right after landing at 1:1 (zero flicker)
    double    camTargetX        = 0.0;   // monitor-local logical coords at screen center
    double    camTargetY        = 0.0;
    double    camZ              = 1.0;

    // Cubic-bezier tween
    double    fromTargetX       = 0.0;
    double    fromTargetY       = 0.0;
    double    fromZ             = 1.0;
    double    toTargetX         = 0.0;
    double    toTargetY         = 0.0;
    double    toZ               = 1.0;
    bool      camTweening       = false;
    bool      tweenZoomAnchored = false;
    double    tweenStartMs      = 0.0;
    double    tweenDurMs        = DUR_ZOOM_MS;
    bool      landing           = false;
    PHLWINDOWREF focusTarget;

    // Pan & inertia
    bool      panning           = false;
    Vector2D  panLastMouse      = {0.0, 0.0};
    double    panLastMs         = 0.0;
    double    panVx             = 0.0;
    double    panVy             = 0.0;
    bool      panCoasting       = false;
    double    lastTickMs        = 0.0;

    // Dragging a window on canvas
    PHLWINDOWREF dragWin;
    Vector2D  dragStartMouse    = {0.0, 0.0};
    Vector2D  dragOrigPos       = {0.0, 0.0};
    bool      dragged           = false;

    // Right-click (tap = Quick Action radial menu; drag = draw box to spawn normal Kitty)
    bool      rbtnDown          = false;
    bool      rbtnDragging      = false;
    Vector2D  rbtnStartMouse    = {0.0, 0.0};
    Vector2D  rbtnCurMouse      = {0.0, 0.0};

    // Wheel accumulator (15.0 Wayland axis units = 1 notch)
    double    wheelAcc          = 0.0;
};

struct WsKey {
    MONITORID   monId = -1;
    std::string wsAddr;
    bool        operator==(const WsKey& o) const = default;
};

struct WsKeyHash {
    size_t operator()(const WsKey& k) const noexcept {
        return std::hash<int64_t>{}(k.monId) ^ (std::hash<std::string>{}(k.wsAddr) << 1);
    }
};

std::unordered_map<WsKey, WorkspaceCam, WsKeyHash> g_cams;

PHLMONITOR findMonitorAt(const Vector2D& pos) {
    if (State::monitorState()) {
        for (const auto& m : State::monitorState()->monitors()) {
            if (!m)
                continue;
            if (pos.x >= m->m_position.x && pos.x < m->m_position.x + m->m_size.x &&
                pos.y >= m->m_position.y && pos.y < m->m_position.y + m->m_size.y)
                return m;
        }
    }
    if (Desktop::focusState() && Desktop::focusState()->monitor())
        return Desktop::focusState()->monitor();
    if (State::monitorState() && !State::monitorState()->monitors().empty())
        return State::monitorState()->monitors().front();
    return nullptr;
}

WorkspaceCam* findCam(PHLMONITOR mon, PHLWORKSPACE ws) {
    if (!mon || !ws)
        return nullptr;
    auto it = g_cams.find(WsKey{mon->m_id, ws->addressableName()});
    return it != g_cams.end() ? &it->second : nullptr;
}

WorkspaceCam& ensureCam(PHLMONITOR mon, PHLWORKSPACE ws) {
    WsKey key{mon->m_id, ws->addressableName()};
    auto  it = g_cams.find(key);
    if (it == g_cams.end()) {
        WorkspaceCam c;
        c.camTargetX = mon->m_size.x * 0.5;
        c.camTargetY = mon->m_size.y * 0.5;
        c.toTargetX  = c.camTargetX;
        c.toTargetY  = c.camTargetY;
        auto [ins, _] = g_cams.emplace(key, std::move(c));
        return ins->second;
    }
    return it->second;
}

bool camTransformed(const WorkspaceCam& c, PHLMONITOR mon) {
    if (!mon)
        return false;
    const double cx = mon->m_size.x * 0.5;
    const double cy = mon->m_size.y * 0.5;
    return c.camZ < 0.9995 || std::abs(c.camTargetX - cx) > 0.5 || std::abs(c.camTargetY - cy) > 0.5;
}

void damage(PHLMONITOR mon) {
    if (mon && g_pHyprRenderer)
        g_pHyprRenderer->damageMonitor(mon);
}

void stopMotion(WorkspaceCam& c) {
    c.camTweening = false;
    c.panCoasting = false;
    c.panVx       = 0.0;
    c.panVy       = 0.0;
    c.toTargetX   = c.camTargetX;
    c.toTargetY   = c.camTargetY;
    c.toZ         = c.camZ;
}

void beginTween(WorkspaceCam& c, double tx, double ty, double tz, double durMs, bool anchored) {
    c.panCoasting       = false;
    c.panVx             = 0.0;
    c.panVy             = 0.0;
    c.fromTargetX       = c.camTargetX;
    c.fromTargetY       = c.camTargetY;
    c.fromZ             = c.camZ;
    c.toTargetX         = tx;
    c.toTargetY         = ty;
    c.toZ               = tz;
    c.tweenZoomAnchored = anchored;
    c.tweenStartMs      = nowMs();
    c.tweenDurMs        = std::max(1.0, durMs);
    c.camTweening       = true;
}

void zoomStepAt(WorkspaceCam& c, PHLMONITOR mon, const Vector2D& localMouse, int dir) {
    if (!mon || c.landing)
        return;
    const double gx = c.camTweening ? c.toTargetX : c.camTargetX;
    const double gy = c.camTweening ? c.toTargetY : c.camTargetY;
    const double gz = std::max(0.01, c.camTweening ? c.toZ : c.camZ);

    double nextZ = dir > 0 ? gz * ZOOM_STEP : gz / ZOOM_STEP;
    if (dir > 0 && nextZ >= 0.965)
        nextZ = ZOOM_MAX;
    nextZ = std::clamp(nextZ, ZOOM_MIN, ZOOM_MAX);
    if (std::abs(nextZ - gz) < 0.0005 && nextZ < ZOOM_MAX)
        return;

    const double cx    = mon->m_size.x * 0.5;
    const double cy    = mon->m_size.y * 0.5;
    const double useAx = dir < 0 ? cx : localMouse.x;
    const double useAy = dir < 0 ? cy : localMouse.y;
    const double pwx   = gx + (useAx - cx) / gz;
    const double pwy   = gy + (useAy - cy) / gz;
    const double nextTx = pwx - (useAx - cx) / nextZ;
    const double nextTy = pwy - (useAy - cy) / nextZ;

    if (nextZ >= 0.999) {
        c.focusTarget.reset();
        c.landing = true;
        beginTween(c, std::round(nextTx), std::round(nextTy), 1.0, DUR_ZOOM_MS, true);
    } else {
        beginTween(c, nextTx, nextTy, nextZ, DUR_ZOOM_MS, dir > 0);
    }
    damage(mon);
}

PHLWINDOW hitWindowWorld(PHLMONITOR mon, PHLWORKSPACE ws, const WorkspaceCam& c, const Vector2D& localMouse) {
    if (!mon || !ws || !Desktop::windowState())
        return nullptr;
    const double   z  = std::max(0.01, c.camZ);
    const Vector2D wp = {
        c.camTargetX + (localMouse.x - mon->m_size.x * 0.5) / z,
        c.camTargetY + (localMouse.y - mon->m_size.y * 0.5) / z,
    };
    const auto& wins = Desktop::windowState()->windows();
    // Iterate in reverse so topmost rendered window wins hit-test
    for (auto it = wins.rbegin(); it != wins.rend(); ++it) {
        const auto& w = *it;
        if (!w || !w->mapped() || w->isHidden() || w->m_workspace != ws)
            continue;
        if (w->m_state & Desktop::View::WINDOW_STATE_PINNED)
            continue;
        const CBox     box = w->getWindowMainSurfaceBox();
        const Vector2D pos = box.pos() - mon->m_position;
        const Vector2D sz  = box.size();
        if (wp.x >= pos.x && wp.x <= pos.x + sz.x && wp.y >= pos.y && wp.y <= pos.y + sz.y)
            return w;
    }
    return nullptr;
}

void enterWindow(WorkspaceCam& c, PHLMONITOR mon, PHLWINDOW w) {
    if (!mon || !w || c.landing)
        return;
    if (Desktop::windowState())
        Desktop::windowState()->raise(w);
    const CBox     box      = w->getWindowMainSurfaceBox();
    const Vector2D pos      = box.pos() - mon->m_position;
    const Vector2D sz       = box.size();
    const double   workOffX = (mon->m_reservedArea.left() - mon->m_reservedArea.right()) * 0.5;
    const double   workOffY = (mon->m_reservedArea.top() - mon->m_reservedArea.bottom()) * 0.5;
    c.focusTarget           = w;
    c.landing               = true;
    beginTween(c, std::round(pos.x + sz.x * 0.5 - workOffX), std::round(pos.y + sz.y * 0.5 - workOffY), 1.0, DUR_CAMERA_MS, false);
    damage(mon);
}

void landAtCurrentCenter(WorkspaceCam& c, PHLMONITOR mon) {
    if (!mon || c.landing)
        return;
    const double gx = c.camTweening ? c.toTargetX : c.camTargetX;
    const double gy = c.camTweening ? c.toTargetY : c.camTargetY;
    c.focusTarget.reset();
    c.landing = true;
    beginTween(c, std::round(gx), std::round(gy), 1.0, DUR_CAMERA_MS * 0.65, false);
    damage(mon);
}

void shiftWorkspaceWindows(PHLMONITOR mon, PHLWORKSPACE ws, double dx, double dy) {
    if (!mon || !ws || !Desktop::windowState())
        return;
    if (std::abs(dx) < 0.5 && std::abs(dy) < 0.5)
        return;
    const Vector2D delta{std::round(dx), std::round(dy)};
    for (const auto& w : Desktop::windowState()->windows()) {
        if (!w || !w->mapped() || w->isHidden() || w->m_workspace != ws)
            continue;
        if (w->m_state & Desktop::View::WINDOW_STATE_PINNED)
            continue;
        if (!w->isFloating())
            continue;
        w->move(w->getWindowMainSurfaceBox().pos() + delta);
        w->finishAnimation();
    }
}

void finishLanding(WorkspaceCam& c, PHLMONITOR mon) {
    const double panDx = std::round(mon->m_size.x * 0.5 - c.toTargetX);
    const double panDy = std::round(mon->m_size.y * 0.5 - c.toTargetY);
    auto         win   = c.focusTarget.lock();
    auto         ws    = mon->m_activeWorkspace;

    // Reset camera to 1:1, exit zoomMode so 100% apps receive normal clicks/scrolls,
    // commit real window positions atomically, and run 2 full-damage settle frames for zero flicker.
    c.camTargetX   = mon->m_size.x * 0.5;
    c.camTargetY   = mon->m_size.y * 0.5;
    c.toTargetX    = c.camTargetX;
    c.toTargetY    = c.camTargetY;
    c.camZ         = 1.0;
    c.toZ          = 1.0;
    c.camTweening  = false;
    c.panCoasting  = false;
    c.landing      = false;
    c.zoomMode     = false;
    c.settleFrames = 2;
    c.wheelAcc     = 0.0;
    c.rbtnDown     = false;
    c.rbtnDragging = false;
    c.focusTarget.reset();

    shiftWorkspaceWindows(mon, ws, panDx, panDy);

    if (win && win->mapped() && Desktop::focusState())
        Desktop::focusState()->fullWindowFocus(win, Desktop::FOCUS_REASON_CLICK);

    damage(mon);
}

// ---------------------------------------------------------------------------
// Hyprland Renderer Hooks & Render Stage Transforms
// ---------------------------------------------------------------------------

// Custom pass element: applies renderModif while disabling CRenderPass simplification
// and partial-damage scissoring so off-screen windows & zoomed-out frames never clip or tear.
class CInfZoomPassElement : public IPassElement {
  public:
    struct SData {
        Render::SRenderModifData modif;
        bool                     hasModif        = false;
        bool                     setTransformDmg = false;
        bool                     transformDmgVal = true;
        bool                     fullDmg         = true;
    };

    explicit CInfZoomPassElement(const SData& d) : m_data(d) {}

    std::vector<UP<IPassElement>> draw(Render::CRenderContext& ctx) override {
        if (m_data.hasModif)
            ctx.m_data.renderModif = m_data.modif;
        if (m_data.setTransformDmg)
            ctx.m_data.transformDamage = m_data.transformDmgVal;
        return {};
    }

    bool             needsLiveBlur(Render::CRenderContext&) override { return false; }
    bool             needsPrecomputeBlur(Render::CRenderContext&) override { return false; }
    bool             undiscardable(Render::CRenderContext&) override { return true; }
    bool             disableSimplification(Render::CRenderContext&) override { return m_data.fullDmg; }
    bool             requiresFullDamage(Render::CRenderContext&) override { return m_data.fullDmg; }
    const char*      passName() override { return "CInfZoomPassElement"; }
    ePassElementType type() override { return EK_CUSTOM; }

    SData m_data;
};

void pushZoomPass(Render::CRenderContext& ctx, const CInfZoomPassElement::SData& data) {
    auto* pass = ctx.m_currentPass ? ctx.m_currentPass : &ctx.m_pass;
    pass->add(makeUnique<CInfZoomPassElement>(data));
}

void onRenderStage(const Event::SRenderStageEvent& ev) {
    if (!ev.monitor || !ev.monitor->m_activeWorkspace)
        return;
    auto  mon = ev.monitor;
    auto* c   = findCam(mon, mon->m_activeWorkspace);
    // Only touch rendering while in canvas zoomMode or during the 2 landing/exit settle frames (0% idle overhead at 1:1).
    if (!c || ((!c->infActive || !c->zoomMode) && c->settleFrames <= 0))
        return;

    // RENDER_POST has no live CRenderContext, and runs AFTER damage is cleared for the committed frame.
    // Scheduling damage here keeps 60/144 FPS animations running continuously and stops at 0% idle CPU when settled.
    if (ev.stage == RENDER_POST) {
        if (c->settleFrames > 0) {
            c->settleFrames--;
            if (c->settleFrames > 0)
                damage(mon);
        } else if (c->camTweening || c->panCoasting) {
            damage(mon);
        }
        return;
    }

    if (!ev.context.has_value())
        return;

    auto& ctx = ev.context->get();
    if (ctx.m_renderingSnapshot)
        return;

    const double s = mon->m_scale > 0.f ? static_cast<double>(mon->m_scale) : 1.0;

    // Keep wallpaper completely static (1:1, no zoom/parallax); transform ONLY workspace windows.
    if (ev.stage == RENDER_PRE_WINDOWS) {
        if (c->zoomMode && camTransformed(*c, mon)) {
            const double   z   = std::max(0.01, c->camZ);
            const Vector2D ctr = mon->m_size * 0.5;
            const Vector2D t   = ((ctr / z) - Vector2D{c->camTargetX, c->camTargetY}) * s;
            CInfZoomPassElement::SData d;
            d.hasModif        = true;
            d.setTransformDmg = true;
            d.transformDmgVal = true;
            d.fullDmg         = true;
            d.modif.modifs.emplace_back(Render::SRenderModifData::RMOD_TYPE_TRANSLATE, t);
            d.modif.modifs.emplace_back(Render::SRenderModifData::RMOD_TYPE_SCALE, static_cast<float>(z));
            pushZoomPass(ctx, d);
        } else if (c->settleFrames > 0) {
            // 2 full-damage settle frames on landing at 1:1 prevent any 1-frame partial-damage flicker.
            CInfZoomPassElement::SData d;
            d.hasModif        = true;
            d.setTransformDmg = true;
            d.transformDmgVal = true;
            d.fullDmg         = true;
            pushZoomPass(ctx, d);
        }
        return;
    }

    if (ev.stage == RENDER_POST_WINDOWS || ev.stage == RENDER_LAST_MOMENT) {
        if (c->zoomMode && camTransformed(*c, mon)) {
            CInfZoomPassElement::SData d;
            d.hasModif        = true;
            d.setTransformDmg = true;
            d.transformDmgVal = true;
            d.fullDmg         = true;
            pushZoomPass(ctx, d);
        }
        // Draw live right-click Kitty selection box in screen pixel coordinates above zoomed windows
        if (ev.stage == RENDER_POST_WINDOWS && c->zoomMode && c->rbtnDragging) {
            const double x0 = std::min(c->rbtnStartMouse.x, c->rbtnCurMouse.x) * s;
            const double y0 = std::min(c->rbtnStartMouse.y, c->rbtnCurMouse.y) * s;
            const double bw = std::abs(c->rbtnCurMouse.x - c->rbtnStartMouse.x) * s;
            const double bh = std::abs(c->rbtnCurMouse.y - c->rbtnStartMouse.y) * s;
            if (bw >= 2.0 && bh >= 2.0) {
                auto* pass = ctx.m_currentPass ? ctx.m_currentPass : &ctx.m_pass;
                CRectPassElement::SRectData fill;
                fill.box   = CBox{x0, y0, bw, bh};
                fill.color = CHyprColor{0.75, 0.78, 0.86, 0.16};
                fill.round = static_cast<int>(std::round(10.0 * s));
                pass->add(makeUnique<CRectPassElement>(fill));

                const double t      = std::max(1.0, std::round(2.0 * s));
                const CHyprColor bd = CHyprColor{0.84, 0.87, 0.94, 0.72};
                auto addEdge = [&](double ex, double ey, double ew, double eh) {
                    CRectPassElement::SRectData edge;
                    edge.box   = CBox{ex, ey, ew, eh};
                    edge.color = bd;
                    pass->add(makeUnique<CRectPassElement>(edge));
                };
                addEdge(x0, y0, bw, t);
                addEdge(x0, y0 + bh - t, bw, t);
                addEdge(x0, y0 + t, t, std::max(0.0, bh - 2.0 * t));
                addEdge(x0 + bw - t, y0 + t, t, std::max(0.0, bh - 2.0 * t));
            }
        }
        return;
    }
}

// Keep blur consistently disabled while inf desktop is active so zooming in/out across 100% never flickers/pops blur;
// native blur returns automatically when inf desktop is turned off.
bool isWindowInInfDesktop(const Desktop::View::CWindow* w) {
    if (!w || !w->m_workspace)
        return false;
    auto mon = w->m_monitor.lock();
    if (!mon)
        return false;
    auto* c = findCam(mon, w->m_workspace);
    return c && c->infActive;
}

bool hkShouldBlur0(const void* thisptr) {
    if (isWindowInInfDesktop(static_cast<const Desktop::View::CWindow*>(thisptr)))
        return false;
    return reinterpret_cast<TOriginShouldBlur0>(g_hookShouldBlur0->m_original)(thisptr);
}

bool hkShouldBlur1(const void* thisptr, const Render::SWindowRenderPresentation& pres) {
    if (isWindowInInfDesktop(static_cast<const Desktop::View::CWindow*>(thisptr)))
        return false;
    return reinterpret_cast<TOriginShouldBlur1>(g_hookShouldBlur1->m_original)(thisptr, pres);
}

CRegion hkVisibleRegion(CSurfacePassElement* self, Render::CRenderContext& ctx, bool& cancel) {
    if (self && self->m_data.pWindow) {
        auto mon = self->m_data.pMonitor.lock();
        if (mon && self->m_data.pWindow->m_workspace && !ctx.m_renderingSnapshot) {
            if (auto* c = findCam(mon, self->m_data.pWindow->m_workspace); c && c->infActive && c->zoomMode && camTransformed(*c, mon)) {
                cancel             = false;
                const double s     = mon->m_scale > 0.f ? static_cast<double>(mon->m_scale) : 1.0;
                const double z     = std::max(0.01, c->camZ);
                const double halfW = (mon->m_size.x * 0.5) / z;
                const double halfH = (mon->m_size.y * 0.5) / z;
                // CRenderPass::render resets ctx.m_data.damage = el.elementDamage before each element;
                // expand ctx.m_data.damage here in world pixels so drawTex's applyToRegion maps it
                // cleanly onto the full monitor viewport instead of shrinking it to the center!
                ctx.m_data.damage = CRegion{CBox{
                    std::floor((c->camTargetX - halfW) * s) - 4.0,
                    std::floor((c->camTargetY - halfH) * s) - 4.0,
                    std::ceil((halfW * 2.0) * s) + 8.0,
                    std::ceil((halfH * 2.0) * s) + 8.0,
                }};
                CBox texBox = self->getTexBox();
                texBox.scale(s).round();
                return CRegion{texBox};
            }
        }
    }
    return reinterpret_cast<TOriginVisibleRegion>(g_hookVisibleRegion->m_original)(self, ctx, cancel);
}

void hkDrawBorder(void* thisptr, Render::CRenderContext& ctx, WP<CBorderPassElement> el, const CRegion& dmg) {
    // Pass elements are owned by CUniquePointer in CRenderPass; never call el.lock().
    auto* elSp = el ? el.get() : nullptr;
    auto  mon  = ctx.m_data.pMonitor.lock();
    auto  w    = elSp ? elSp->m_data.window.lock() : nullptr;
    if (!mon && w)
        mon = w->m_monitor.lock();
    auto ws = w ? w->m_workspace : (mon ? mon->m_activeWorkspace : nullptr);

    if (elSp && mon && ws && !ctx.m_renderingSnapshot && ctx.m_data.renderModif.enabled && !ctx.m_data.renderModif.modifs.empty()) {
        if (auto* c = findCam(mon, ws); c && c->infActive && c->zoomMode && camTransformed(*c, mon)) {
            const double s = mon->m_scale > 0.f ? static_cast<double>(mon->m_scale) : 1.0;
            const double z = std::max(0.01, c->camZ);

            // Save context & element state before drawing in pre-transformed monitor pixel coordinates.
            // Disabling renderModif for this call keeps combinedScale() == 1.0 so the border stays a
            // rock-solid integer physical pixel width instead of flickering between 2 -> 1 -> 0 px as
            // roundf(roundf(borderSize * m_scale) * camZ) crosses rounding thresholds while zooming.
            const auto    savedModif        = ctx.m_data.renderModif;
            const bool    savedTransformDmg = ctx.m_data.transformDamage;
            const CRegion savedDamage       = ctx.m_data.damage;
            const CBox    savedBox          = elSp->m_data.box;
            const int     savedRound        = elSp->m_data.round;
            const int     savedOuterRound   = elSp->m_data.outerRound;

            CBox txBox = savedBox;
            ctx.m_data.renderModif.applyToBox(txBox);
            const double rx0 = std::round(txBox.x);
            const double ry0 = std::round(txBox.y);
            const double rx1 = std::round(txBox.x + txBox.width);
            const double ry1 = std::round(txBox.y + txBox.height);
            elSp->m_data.box = CBox{rx0, ry0, std::max(0.0, rx1 - rx0), std::max(0.0, ry1 - ry0)};

            if (savedRound > 0)
                elSp->m_data.round = std::max(1, static_cast<int>(std::lround(savedRound * z)));
            if (savedOuterRound >= 0)
                elSp->m_data.outerRound = std::max(0, static_cast<int>(std::lround(savedOuterRound * z)));

            const CRegion fullMonDmg{CBox{
                0.0,
                0.0,
                std::ceil(mon->m_size.x * s) + 4.0,
                std::ceil(mon->m_size.y * s) + 4.0,
            }};
            ctx.m_data.renderModif.enabled = false;
            ctx.m_data.transformDamage     = false;
            ctx.m_data.damage              = fullMonDmg;

            reinterpret_cast<TOriginDrawBorder>(g_hookDrawBorder->m_original)(thisptr, ctx, el, fullMonDmg);

            ctx.m_data.renderModif     = savedModif;
            ctx.m_data.transformDamage = savedTransformDmg;
            ctx.m_data.damage          = savedDamage;
            elSp->m_data.box           = savedBox;
            elSp->m_data.round         = savedRound;
            elSp->m_data.outerRound    = savedOuterRound;
            return;
        }
    }
    reinterpret_cast<TOriginDrawBorder>(g_hookDrawBorder->m_original)(thisptr, ctx, el, dmg);
}

void hkDrawShadow(void* thisptr, Render::CRenderContext& ctx, WP<CShadowPassElement> el, const CRegion& dmg) {
    auto mon = ctx.m_data.pMonitor.lock();
    if (mon && mon->m_activeWorkspace && !ctx.m_renderingSnapshot && ctx.m_data.renderModif.enabled && !ctx.m_data.renderModif.modifs.empty()) {
        if (auto* c = findCam(mon, mon->m_activeWorkspace); c && c->infActive && c->zoomMode && camTransformed(*c, mon)) {
            const double  s     = mon->m_scale > 0.f ? static_cast<double>(mon->m_scale) : 1.0;
            const double  z     = std::max(0.01, c->camZ);
            const double  halfW = (mon->m_size.x * 0.5) / z;
            const double  halfH = (mon->m_size.y * 0.5) / z;
            const CRegion saved = ctx.m_data.damage;
            const CRegion fullWorldDmg{CBox{
                std::floor((c->camTargetX - halfW) * s) - 4.0,
                std::floor((c->camTargetY - halfH) * s) - 4.0,
                std::ceil((halfW * 2.0) * s) + 8.0,
                std::ceil((halfH * 2.0) * s) + 8.0,
            }};
            ctx.m_data.damage = fullWorldDmg;
            reinterpret_cast<TOriginDrawShadow>(g_hookDrawShadow->m_original)(thisptr, ctx, el, fullWorldDmg);
            ctx.m_data.damage = saved;
            return;
        }
    }
    reinterpret_cast<TOriginDrawShadow>(g_hookDrawShadow->m_original)(thisptr, ctx, el, dmg);
}

bool hkShouldRenderWindowInScene(void* thisptr, PHLWINDOW pWindow, PHLMONITOR pMonitor, PHLWORKSPACE pWorkspace, Render::eSceneMode mode) {
    if (pWindow && pMonitor && pWorkspace) {
        if (auto* c = findCam(pMonitor, pWorkspace); c && c->infActive && (c->zoomMode || camTransformed(*c, pMonitor))) {
            if (pWindow->mapped() && !pWindow->isHidden() && pWindow->m_workspace == pWorkspace &&
                !(pWindow->m_state & Desktop::View::WINDOW_STATE_PINNED)) {
                return true;
            }
        }
    }
    return reinterpret_cast<TOriginShouldRenderWin>(g_hookShouldRenderWin->m_original)(
        thisptr, pWindow, pMonitor, pWorkspace, mode);
}

// ---------------------------------------------------------------------------
// EventBus Handlers
// ---------------------------------------------------------------------------

void onRenderPre(PHLMONITOR mon) {
    if (!mon || !mon->m_activeWorkspace)
        return;
    auto* c = findCam(mon, mon->m_activeWorkspace);
    if (!c || !c->infActive)
        return;

    const double tNow = nowMs();
    if (c->camTweening) {
        const double p = std::clamp((tNow - c->tweenStartMs) / c->tweenDurMs, 0.0, 1.0);
        const double e = curveEval(p);
        const double z = zoomLerp(c->fromZ, c->toZ, e);
        c->camZ        = z;
        const double u = (c->tweenZoomAnchored && std::abs(c->toZ - c->fromZ) > 1e-5)
                             ? (1.0 / z - 1.0 / c->fromZ) / (1.0 / c->toZ - 1.0 / c->fromZ)
                             : e;
        c->camTargetX  = c->fromTargetX + (c->toTargetX - c->fromTargetX) * u;
        c->camTargetY  = c->fromTargetY + (c->toTargetY - c->fromTargetY) * u;

        if (p >= 1.0) {
            c->camTargetX  = c->toTargetX;
            c->camTargetY  = c->toTargetY;
            c->camZ        = c->toZ;
            c->camTweening = false;
            if (c->landing) {
                finishLanding(*c, mon);
                return;
            }
        }
        damage(mon);
        return;
    }

    if (c->panCoasting) {
        const double dt   = c->lastTickMs > 0.0 ? std::clamp((tNow - c->lastTickMs) / 1000.0, 0.001, 0.033) : 0.016;
        const double damp = std::exp(-PAN_FRICTION * dt);
        c->camTargetX += c->panVx * dt;
        c->camTargetY += c->panVy * dt;
        c->toTargetX = c->camTargetX;
        c->toTargetY = c->camTargetY;
        c->panVx *= damp;
        c->panVy *= damp;
        if (std::hypot(c->panVx, c->panVy) < 12.0) {
            c->panVx       = 0.0;
            c->panVy       = 0.0;
            c->panCoasting = false;
        }
        damage(mon);
    }
    c->lastTickMs = tNow;
}

void startZoomOut(WorkspaceCam& c, PHLMONITOR mon, const Vector2D& localMouse) {
    c.zoomMode     = true;
    c.landing      = false;
    c.settleFrames = 0;
    c.camTargetX   = mon->m_size.x * 0.5;
    c.camTargetY   = mon->m_size.y * 0.5;
    c.camZ         = 1.0;
    c.toTargetX    = c.camTargetX;
    c.toTargetY    = c.camTargetY;
    c.toZ          = 1.0;
    c.wheelAcc     = 0.0;
    zoomStepAt(c, mon, localMouse, -1);
}

bool hitInteractiveLayer(PHLMONITOR mon, const Vector2D& globalMouse) {
    if (!mon || !Desktop::layerState())
        return false;
    for (const auto& ls : Desktop::layerState()->layers()) {
        if (!ls || !ls->mapped() || ls->monitorID() != mon->m_id)
            continue;
        // Layer enum: 0=BACKGROUND, 1=BOTTOM, 2=TOP, 3=OVERLAY
        if (ls->m_layer == 0)
            continue;
        if (ls->m_layer == 1 && ls->m_namespace != "desktopmenu")
            continue;
        if (ls->m_namespace == "anserin-pan-cursor")
            continue;
        const auto& box = ls->m_geometry;
        if (globalMouse.x < box.x || globalMouse.x >= box.x + box.w ||
            globalMouse.y < box.y || globalMouse.y >= box.y + box.h)
            continue;
        auto res = ls->resource();
        if (!res)
            continue;
        const Vector2D local = globalMouse - Vector2D{box.x, box.y};
        auto [hitSurf, _]    = res->at(local, true);
        if (hitSurf)
            return true;
    }
    return false;
}

void postShellEvent(const char* name, std::string data) {
    if (IPC::Socket2::sock())
        IPC::Socket2::sock()->postEvent(IPC::Socket2::SEvent{name, std::move(data)});
}

void onMouseAxis(const IPointer::SAxisEvent& e, Event::SCallbackInfo& info) {
    if (e.axis != WL_POINTER_AXIS_VERTICAL_SCROLL || !g_pInputManager)
        return;
    const Vector2D globalMouse = g_pInputManager->getMouseCoordsInternal();
    auto           mon         = findMonitorAt(globalMouse);
    if (!mon || !mon->m_activeWorkspace)
        return;
    auto* c = findCam(mon, mon->m_activeWorkspace);
    if (!c || !c->infActive)
        return;
    if (hitInteractiveLayer(mon, globalMouse))
        return;

    const bool     superDown  = static_cast<bool>(g_pInputManager->getModsFromAllKBs() & Input::HL_MODIFIER_META);
    const Vector2D localMouse = globalMouse - mon->m_position;

    // At 100% (1:1 normal interactive canvas): apps receive normal scroll/clicks.
    // Scroll down on empty desktop OR Super + Scroll Down from anywhere enters zoomed-out canvas!
    if (!c->zoomMode) {
        if (std::abs(e.delta) < 1e-6) {
            c->wheelAcc = 0.0;
            return;
        }
        if (e.delta > 0.0) {
            const bool overEmpty = (hitWindowWorld(mon, mon->m_activeWorkspace, *c, localMouse) == nullptr);
            if (superDown || overEmpty) {
                info.cancelled = true;
                c->wheelAcc += e.delta;
                if (c->wheelAcc >= 15.0) {
                    c->wheelAcc -= 15.0;
                    startZoomOut(*c, mon, localMouse);
                }
            }
        }
        return;
    }

    // In zoomed-out canvas mode (<100%): wheel zooms 8%..100% smoothly!
    info.cancelled = true;
    if (c->landing)
        return;

    // Wayland standard: 15.0 axis units = 1 discrete wheel notch (+ = scroll down = zoom out)
    if (std::abs(e.delta) < 1e-6) {
        c->wheelAcc = 0.0;
        return;
    }
    if (std::abs(e.delta) < 0.05)
        return;
    c->wheelAcc += e.delta;
    while (std::abs(c->wheelAcc) >= 15.0) {
        const int dir = c->wheelAcc > 0.0 ? -1 : 1;
        c->wheelAcc -= (c->wheelAcc > 0.0 ? 15.0 : -15.0);
        zoomStepAt(*c, mon, localMouse, dir);
    }
}

void onMouseButton(const IPointer::SButtonEvent& e, Event::SCallbackInfo& info) {
    if (!g_pInputManager)
        return;
    const Vector2D globalMouse = g_pInputManager->getMouseCoordsInternal();
    auto           mon         = findMonitorAt(globalMouse);
    if (!mon || !mon->m_activeWorkspace)
        return;
    auto* c = findCam(mon, mon->m_activeWorkspace);
    if (!c || !c->infActive || !c->zoomMode)
        return;

    if (e.button != BTN_LEFT && e.button != BTN_RIGHT)
        return;

    const Vector2D localMouse = globalMouse - mon->m_position;

    if (e.state == WL_POINTER_BUTTON_STATE_PRESSED) {
        // Let open Anserin shell UI (Quick Action radial menu, Control Center, BlankPanel, bar) handle its own clicks
        if (hitInteractiveLayer(mon, globalMouse))
            return;

        info.cancelled = true;
        if (c->landing)
            return;
        if (e.button == BTN_RIGHT) {
            c->rbtnDown       = true;
            c->rbtnDragging   = false;
            c->rbtnStartMouse = localMouse;
            c->rbtnCurMouse   = localMouse;
            return;
        }
        postShellEvent("anserin_inf_menu_hide", "");
        stopMotion(*c);
        auto hit = hitWindowWorld(mon, mon->m_activeWorkspace, *c, localMouse);
        if (hit) {
            c->dragWin        = hit;
            c->dragStartMouse = localMouse;
            c->dragOrigPos    = hit->getWindowMainSurfaceBox().pos();
            c->dragged        = false;
        } else {
            c->panning      = true;
            c->panLastMouse = localMouse;
            c->panLastMs    = 0.0;
            c->panVx        = 0.0;
            c->panVy        = 0.0;
        }
    } else {
        // Button released
        if (e.button == BTN_RIGHT) {
            if (!c->rbtnDown)
                return;
            info.cancelled   = true;
            const bool dragged = c->rbtnDragging;
            c->rbtnDown      = false;
            c->rbtnDragging  = false;
            if (!dragged) {
                postShellEvent("anserin_inf_rclick",
                               std::format("{},{},{}", mon->m_name, std::lround(localMouse.x), std::lround(localMouse.y)));
            } else {
                damage(mon);
                const double sx = std::min(c->rbtnStartMouse.x, c->rbtnCurMouse.x);
                const double sy = std::min(c->rbtnStartMouse.y, c->rbtnCurMouse.y);
                const double sw = std::abs(c->rbtnCurMouse.x - c->rbtnStartMouse.x);
                const double sh = std::abs(c->rbtnCurMouse.y - c->rbtnStartMouse.y);
                if (sw >= 24.0 && sh >= 24.0) {
                    const double z  = std::max(0.01, c->camZ);
                    const double wx = mon->m_position.x + c->camTargetX + (sx - mon->m_size.x * 0.5) / z;
                    const double wy = mon->m_position.y + c->camTargetY + (sy - mon->m_size.y * 0.5) / z;
                    const double ww = sw / z;
                    const double wh = sh / z;
                    postShellEvent("anserin_inf_spawn",
                                   std::format("{},{},{},{}", std::lround(wx), std::lround(wy), std::lround(ww), std::lround(wh)));
                }
            }
            return;
        }
        if (auto dw = c->dragWin.lock()) {
            info.cancelled        = true;
            const bool wasDragged = c->dragged;
            c->dragWin.reset();
            c->dragged = false;
            if (!wasDragged)
                enterWindow(*c, mon, dw);
        }
        if (c->panning) {
            info.cancelled = true;
            c->panning     = false;
            if (c->panLastMs > 0.0 && (nowMs() - c->panLastMs) < 90.0 && std::hypot(c->panVx, c->panVy) > 25.0) {
                c->panCoasting = true;
                c->lastTickMs  = nowMs();
                damage(mon);
            } else {
                c->panVx = 0.0;
                c->panVy = 0.0;
            }
        }
    }
}

void onMouseMove(const Vector2D& globalMouse, Event::SCallbackInfo& info) {
    auto mon = findMonitorAt(globalMouse);
    if (!mon || !mon->m_activeWorkspace)
        return;
    auto* c = findCam(mon, mon->m_activeWorkspace);
    if (!c || !c->infActive || !c->zoomMode)
        return;

    const Vector2D localMouse = globalMouse - mon->m_position;
    if (c->rbtnDown) {
        info.cancelled  = true;
        c->rbtnCurMouse = localMouse;
        if (!c->rbtnDragging && std::hypot(localMouse.x - c->rbtnStartMouse.x, localMouse.y - c->rbtnStartMouse.y) >= 6.0) {
            c->rbtnDragging = true;
            postShellEvent("anserin_inf_menu_hide", "");
        }
        if (c->rbtnDragging)
            damage(mon);
        return;
    }
    if (auto dw = c->dragWin.lock()) {
        info.cancelled = true;
        const Vector2D d = localMouse - c->dragStartMouse;
        if (!c->dragged && std::hypot(d.x, d.y) > 6.0) {
            c->dragged = true;
            if (Desktop::windowState())
                Desktop::windowState()->raise(dw);
        }
        if (c->dragged) {
            const double z = std::max(0.01, c->camZ);
            dw->move(c->dragOrigPos + (d / z));
            dw->finishAnimation();
            damage(mon);
        }
        return;
    }

    if (c->panning) {
        info.cancelled     = true;
        const Vector2D d   = localMouse - c->panLastMouse;
        const double   now = nowMs();
        const double   dts = (now - c->panLastMs) / 1000.0;
        const double   z   = std::max(0.01, c->camZ);
        if (c->panLastMs <= 0.0 || dts > 0.12 || dts < 0.0005) {
            if (c->panLastMs <= 0.0 || dts > 0.12) {
                c->panVx = 0.0;
                c->panVy = 0.0;
            }
        } else {
            const double a   = 1.0 - std::exp(-dts / 0.04);
            const double svx = std::clamp(-d.x / z / dts, -9000.0, 9000.0);
            const double svy = std::clamp(-d.y / z / dts, -9000.0, 9000.0);
            c->panVx += (svx - c->panVx) * a;
            c->panVy += (svy - c->panVy) * a;
        }
        c->panLastMs    = now;
        c->panLastMouse = localMouse;
        c->camTargetX -= d.x / z;
        c->camTargetY -= d.y / z;
        c->toTargetX = c->camTargetX;
        c->toTargetY = c->camTargetY;
        damage(mon);
    }
}

void onKeyboardKey(const IKeyboard::SKeyEvent& e, Event::SCallbackInfo& info) {
    if (e.state != WL_KEYBOARD_KEY_STATE_PRESSED || e.keycode != KEY_ESC || !g_pInputManager)
        return;
    auto mon = findMonitorAt(g_pInputManager->getMouseCoordsInternal());
    if (!mon || !mon->m_activeWorkspace)
        return;
    auto* c = findCam(mon, mon->m_activeWorkspace);
    if (!c || !c->infActive || !c->zoomMode)
        return;
    if (camTransformed(*c, mon)) {
        info.cancelled = true;
        landAtCurrentCenter(*c, mon);
    }
}

// ---------------------------------------------------------------------------
// Dispatcher: anserin:infzoom <enter|off|zoom_out|zoom_in|reset|status>
// ---------------------------------------------------------------------------

// Parse optional "<monId> <wsId>" suffix so desktop.lua targets the exact workspace even when the cursor is on another monitor.
void resolveTargetMonWs(const std::string& arg, std::string& outCmd, PHLMONITOR& outMon, PHLWORKSPACE& outWs) {
    outCmd = arg;
    outMon = nullptr;
    outWs  = nullptr;

    const auto sp1 = arg.find(' ');
    if (sp1 != std::string::npos) {
        outCmd           = arg.substr(0, sp1);
        std::string rest = arg.substr(sp1 + 1);
        while (!rest.empty() && rest.front() == ' ')
            rest.erase(rest.begin());
        const auto sp2 = rest.find(' ');
        if (sp2 != std::string::npos && State::monitorState()) {
            try {
                const int64_t     monId = std::stoll(rest.substr(0, sp2));
                const std::string wsStr = rest.substr(sp2 + 1);
                for (const auto& m : State::monitorState()->monitors()) {
                    if (m && m->m_id == monId) {
                        outMon = m;
                        break;
                    }
                }
                if (outMon && outMon->m_activeWorkspace && outMon->m_activeWorkspace->addressableName() == wsStr) {
                    outWs = outMon->m_activeWorkspace;
                } else if (Desktop::windowState()) {
                    for (const auto& w : Desktop::windowState()->windows()) {
                        if (w && w->m_workspace && w->m_workspace->addressableName() == wsStr) {
                            outWs = w->m_workspace;
                            break;
                        }
                    }
                }
            } catch (...) {
            }
        }
    }

    if (!outMon) {
        const Vector2D mouse = g_pInputManager ? g_pInputManager->getMouseCoordsInternal() : Vector2D{0, 0};
        outMon               = findMonitorAt(mouse);
    }
    if (!outWs && outMon)
        outWs = outMon->m_activeWorkspace;
}

SDispatchResult dispatchInfZoom(std::string arg) {
    const Vector2D mouse = g_pInputManager ? g_pInputManager->getMouseCoordsInternal() : Vector2D{0, 0};
    std::string    cmd;
    PHLMONITOR     mon;
    PHLWORKSPACE   ws;
    resolveTargetMonWs(arg, cmd, mon, ws);

    if (cmd == "off_all") {
        for (auto& [_, c] : g_cams) {
            c.infActive    = false;
            c.zoomMode     = false;
            c.settleFrames = 2;
            c.camTweening  = false;
            c.panCoasting  = false;
            c.landing      = false;
            c.camZ         = 1.0;
            c.dragWin.reset();
            c.panning      = false;
            c.rbtnDown     = false;
            c.rbtnDragging = false;
        }
        if (State::monitorState()) {
            for (const auto& m : State::monitorState()->monitors()) {
                if (m)
                    damage(m);
            }
        }
        return SDispatchResult{.success = true, .error = ""};
    }

    if (!mon || !ws)
        return SDispatchResult{.success = false, .error = "no active monitor/workspace"};

    if (cmd == "enter") {
        auto& c        = ensureCam(mon, ws);
        c.infActive    = true;
        c.zoomMode     = true;
        c.landing      = false;
        c.settleFrames = 0;
        c.camTargetX   = mon->m_size.x * 0.5;
        c.camTargetY   = mon->m_size.y * 0.5;
        c.camZ         = 1.0;
        c.wheelAcc     = 0.0;
        c.rbtnDown     = false;
        c.rbtnDragging = false;
        // Smoothly zoom out 30% (100% -> 70%) when enabling inf desktop
        beginTween(c, c.camTargetX, c.camTargetY, ZOOM_ENTER, DUR_ZOOM_MS, false);
        damage(mon);
        return SDispatchResult{.success = true, .error = ""};
    }

    if (cmd == "off") {
        if (auto* c = findCam(mon, ws)) {
            c->infActive    = false;
            c->zoomMode     = false;
            c->settleFrames = 2;
            c->camTweening  = false;
            c->panCoasting  = false;
            c->landing      = false;
            c->camZ         = 1.0;
            c->camTargetX   = mon->m_size.x * 0.5;
            c->camTargetY   = mon->m_size.y * 0.5;
            c->dragWin.reset();
            c->panning      = false;
            c->rbtnDown     = false;
            c->rbtnDragging = false;
        }
        damage(mon);
        return SDispatchResult{.success = true, .error = ""};
    }

    if (cmd == "zoom_out" || cmd == "zoom_in") {
        // Never silently re-enable inf desktop when it is off in desktop.lua.
        auto* c = findCam(mon, ws);
        if (!c || !c->infActive)
            return SDispatchResult{.success = false, .error = "inactive"};
        if (!c->zoomMode && cmd == "zoom_out") {
            startZoomOut(*c, mon, mouse - mon->m_position);
        } else if (c->zoomMode) {
            zoomStepAt(*c, mon, mouse - mon->m_position, cmd == "zoom_out" ? -1 : 1);
        }
        return SDispatchResult{.success = true, .error = ""};
    }

    if (cmd == "reset") {
        if (auto* c = findCam(mon, ws); c && c->zoomMode)
            landAtCurrentCenter(*c, mon);
        return SDispatchResult{.success = true, .error = ""};
    }

    if (cmd == "unfullscreen") {
        PHLWORKSPACE targetWs = ws;
        if (arg.size() > 13 && arg.find(' ', 13) == std::string::npos && Desktop::windowState()) {
            const std::string wsStr = arg.substr(13);
            for (const auto& w : Desktop::windowState()->windows()) {
                if (w && w->m_workspace && w->m_workspace->addressableName() == wsStr) {
                    targetWs = w->m_workspace;
                    break;
                }
            }
        }
        if (Fullscreen::controller() && Desktop::windowState()) {
            for (const auto& w : Desktop::windowState()->windows()) {
                if (w && w->mapped() && w->m_workspace == targetWs) {
                    const auto fsm = Fullscreen::controller()->getFullscreenModes(w);
                    if (fsm.internal != Fullscreen::FSMODE_NONE || fsm.client != Fullscreen::FSMODE_NONE)
                        Fullscreen::controller()->setFullscreenMode(w, Fullscreen::FSMODE_NONE, Fullscreen::FSMODE_NONE);
                }
            }
        }
        return SDispatchResult{.success = true, .error = ""};
    }

    if (cmd == "is_zoom_mode") {
        auto* c = findCam(mon, ws);
        return SDispatchResult{.success = (c && c->infActive && c->zoomMode), .error = ""};
    }

    if (cmd == "is_active") {
        auto* c = findCam(mon, ws);
        return SDispatchResult{.success = (c && c->infActive), .error = ""};
    }

    if (cmd == "ensure_active") {
        auto& c     = ensureCam(mon, ws);
        c.infActive = true;
        return SDispatchResult{.success = true, .error = ""};
    }

    if (cmd == "focus_under_cursor") {
        auto* c = findCam(mon, ws);
        if (!c || !c->infActive || !c->zoomMode)
            return SDispatchResult{.success = false, .error = ""};
        auto hit = hitWindowWorld(mon, ws, *c, mouse - mon->m_position);
        if (!hit)
            return SDispatchResult{.success = false, .error = ""};
        if (Desktop::focusState())
            Desktop::focusState()->fullWindowFocus(hit, Desktop::FOCUS_REASON_CLICK);
        return SDispatchResult{.success = true, .error = ""};
    }

    if (cmd == "status") {
        auto* c = findCam(mon, ws);
        if (!c)
            return SDispatchResult{.success = true, .error = "inactive"};
        return SDispatchResult{
            .success = true,
            .error   = std::format("inf={} zoomMode={} z={:.3f} target=({:.1f},{:.1f}) tween={} coast={} bh={} sh={}",
                                   c->infActive ? 1 : 0, c->zoomMode ? 1 : 0, c->camZ, c->camTargetX, c->camTargetY,
                                   c->camTweening ? 1 : 0, c->panCoasting ? 1 : 0,
                                   g_hookDrawBorder ? 1 : 0, g_hookDrawShadow ? 1 : 0),
        };
    }

    return SDispatchResult{.success = false, .error = "unknown arg: " + arg};
}

int luaInfZoom(lua_State* L) {
    const char* s = lua_tolstring(L, 1, nullptr);
    std::string arg{s ? s : ""};
    if (arg == "window_under_cursor") {
        const Vector2D mouse = g_pInputManager ? g_pInputManager->getMouseCoordsInternal() : Vector2D{0, 0};
        auto           mon   = findMonitorAt(mouse);
        if (mon && mon->m_activeWorkspace) {
            if (auto* c = findCam(mon, mon->m_activeWorkspace); c && c->infActive && c->zoomMode) {
                auto hit = hitWindowWorld(mon, mon->m_activeWorkspace, *c, mouse - mon->m_position);
                if (hit) {
                    const std::string addr = std::format("0x{:x}", reinterpret_cast<uintptr_t>(hit.get()));
                    lua_pushboolean(L, 1);
                    lua_pushstring(L, addr.c_str());
                    lua_pushinteger(L, static_cast<lua_Integer>(hit->backend().pid()));
                    return 3;
                }
            }
        }
        lua_pushboolean(L, 0);
        return 1;
    }
    if (arg == "world_cursor") {
        const Vector2D mouse = g_pInputManager ? g_pInputManager->getMouseCoordsInternal() : Vector2D{0, 0};
        auto           mon   = findMonitorAt(mouse);
        double         wx    = mouse.x;
        double         wy    = mouse.y;
        if (mon && mon->m_activeWorkspace) {
            if (auto* c = findCam(mon, mon->m_activeWorkspace); c && c->infActive && c->zoomMode) {
                const Vector2D local = mouse - mon->m_position;
                const double   z     = std::max(0.01, c->camZ);
                wx                   = mon->m_position.x + c->camTargetX + (local.x - mon->m_size.x * 0.5) / z;
                wy                   = mon->m_position.y + c->camTargetY + (local.y - mon->m_size.y * 0.5) / z;
            }
        }
        lua_pushboolean(L, 1);
        lua_pushnumber(L, wx);
        lua_pushnumber(L, wy);
        return 3;
    }
    auto res = dispatchInfZoom(arg);
    lua_pushboolean(L, res.success ? 1 : 0);
    return 1;
}

IPC::Socket1::SResponse hyprctlInfZoom(const IPC::Socket1::SRequest& req) {
    std::string arg = req.command;
    const auto  sp  = arg.find(' ');
    arg             = sp != std::string::npos ? arg.substr(sp + 1) : std::string{};
    while (!arg.empty() && arg.front() == ' ')
        arg.erase(arg.begin());
    auto res = dispatchInfZoom(arg);
    if (!res.error.empty())
        return IPC::Socket1::SResponse{res.error};
    return IPC::Socket1::SResponse{res.success ? "ok" : "err"};
}

} // namespace

APICALL EXPORT std::string PLUGIN_API_VERSION() {
    return HYPRLAND_API_VERSION;
}

APICALL EXPORT PLUGIN_DESCRIPTION_INFO PLUGIN_INIT(HANDLE handle) {
    g_handle = handle;

    // Hook shouldRenderWindowInScene so off-screen windows on the infinite canvas render when zoomed out
    {
        auto matches = HyprlandAPI::findFunctionsByName(handle, "shouldRenderWindowInScene");
        if (!matches.empty()) {
            g_hookShouldRenderWin = HyprlandAPI::createFunctionHook(handle, matches.front().address, reinterpret_cast<void*>(&hkShouldRenderWindowInScene));
            if (g_hookShouldRenderWin)
                g_hookShouldRenderWin->hook();
        }
    }

    // Hook CSurfacePassElement::visibleRegion so off-screen windows on the infinite canvas
    // are not clipped to the untransformed monitor bounds [0..monW, 0..monH] before zoom/pan.
    {
        auto matches = HyprlandAPI::findFunctionsByName(handle, "visibleRegion");
        for (const auto& m : matches) {
            if (m.demangled.find("CSurfacePassElement::visibleRegion(") != std::string::npos && !g_hookVisibleRegion) {
                g_hookVisibleRegion = HyprlandAPI::createFunctionHook(handle, m.address, reinterpret_cast<void*>(&hkVisibleRegion));
                if (g_hookVisibleRegion)
                    g_hookVisibleRegion->hook();
            }
        }
    }

    // Hook CWindow::shouldBlur while camZ < 1.0 to avoid Hyprland 0.57.2's double-scaled blur box under RMOD_TYPE_SCALE
    {
        auto matches = HyprlandAPI::findFunctionsByName(handle, "shouldBlur");
        for (const auto& m : matches) {
            if (m.demangled.find("CWindow::shouldBlur()") != std::string::npos && !g_hookShouldBlur0) {
                g_hookShouldBlur0 = HyprlandAPI::createFunctionHook(handle, m.address, reinterpret_cast<void*>(&hkShouldBlur0));
                if (g_hookShouldBlur0)
                    g_hookShouldBlur0->hook();
            } else if (m.demangled.find("CWindow::shouldBlur(Render::SWindowRenderPresentation") != std::string::npos && !g_hookShouldBlur1) {
                g_hookShouldBlur1 = HyprlandAPI::createFunctionHook(handle, m.address, reinterpret_cast<void*>(&hkShouldBlur1));
                if (g_hookShouldBlur1)
                    g_hookShouldBlur1->hook();
            }
        }
    }

    // Hook CGLElementRenderer::draw for CBorderPassElement and CShadowPassElement so borders/shadows
    // expand damage to the full viewport while zoomed and borders keep crisp, steady physical width.
    {
        constexpr const char* kBorderSym =
            "_ZN6Render2GL18CGLElementRenderer4drawERNS_14CRenderContextEN9Hyprutils6Memory12CWeakPointerI18CBorderPassElementEERKNS4_4Math7CRegionE";
        constexpr const char* kShadowSym =
            "_ZN6Render2GL18CGLElementRenderer4drawERNS_14CRenderContextEN9Hyprutils6Memory12CWeakPointerI18CShadowPassElementEERKNS4_4Math7CRegionE";
        if (void* addr = dlsym(RTLD_DEFAULT, kBorderSym)) {
            g_hookDrawBorder = HyprlandAPI::createFunctionHook(handle, addr, reinterpret_cast<void*>(&hkDrawBorder));
            if (g_hookDrawBorder)
                g_hookDrawBorder->hook();
        }
        if (void* addr = dlsym(RTLD_DEFAULT, kShadowSym)) {
            g_hookDrawShadow = HyprlandAPI::createFunctionHook(handle, addr, reinterpret_cast<void*>(&hkDrawShadow));
            if (g_hookDrawShadow)
                g_hookDrawShadow->hook();
        }
    }

    // Dispatcher + hyprctl command + in-process Lua API (hl.plugin.anserin.infzoom)
    HyprlandAPI::addDispatcherV2(handle, "anserin:infzoom", &dispatchInfZoom);
    g_hyprctlCmd = HyprlandAPI::registerHyprCtlCommand(
        handle,
        IPC::Socket1::SCommand{
            .name    = "anserin_infzoom",
            .match   = IPC::Socket1::COMMAND_MATCH_PREFIX,
            .handler = &hyprctlInfZoom,
        });
    (void)HyprlandAPI::addLuaFunction(handle, "anserin", "infzoom", &luaInfZoom);

    // EventBus listeners
    auto& ev = Event::bus()->m_events;
    g_listeners.push_back(ev.render.pre.listen([](PHLMONITOR m) { onRenderPre(m); }));
    g_listeners.push_back(ev.render.stage.listen([](const Event::SRenderStageEvent& s) { onRenderStage(s); }));
    g_listeners.push_back(ev.input.mouse.axis.listen([](const IPointer::SAxisEvent& e, Event::SCallbackInfo& info) { onMouseAxis(e, info); }));
    g_listeners.push_back(ev.input.mouse.button.listen([](const IPointer::SButtonEvent& e, Event::SCallbackInfo& info) { onMouseButton(e, info); }));
    g_listeners.push_back(ev.input.mouse.move.listen([](const Vector2D& p, Event::SCallbackInfo& info) { onMouseMove(p, info); }));
    g_listeners.push_back(ev.input.keyboard.key.listen([](const IKeyboard::SKeyEvent& e, Event::SCallbackInfo& info) { onKeyboardKey(e, info); }));

    return {
        "anserin-inf-zoom",
        "Native progressive-style GPU zoom & pan for Anserin inf desktop",
        "Anserin",
        "0.1.0",
    };
}

APICALL EXPORT void PLUGIN_EXIT() {
    for (auto& [key, cam] : g_cams) {
        cam.infActive    = false;
        cam.zoomMode     = false;
        cam.settleFrames = 0;
        cam.camTweening  = false;
        cam.panCoasting  = false;
        cam.camZ         = 1.0;
    }
    if (State::monitorState()) {
        for (const auto& m : State::monitorState()->monitors()) {
            if (m)
                damage(m);
        }
    }
    g_listeners.clear();
    if (g_hookShouldRenderWin) {
        g_hookShouldRenderWin->unhook();
        HyprlandAPI::removeFunctionHook(g_handle, g_hookShouldRenderWin);
        g_hookShouldRenderWin = nullptr;
    }
    if (g_hookVisibleRegion) {
        g_hookVisibleRegion->unhook();
        HyprlandAPI::removeFunctionHook(g_handle, g_hookVisibleRegion);
        g_hookVisibleRegion = nullptr;
    }
    if (g_hookShouldBlur0) {
        g_hookShouldBlur0->unhook();
        HyprlandAPI::removeFunctionHook(g_handle, g_hookShouldBlur0);
        g_hookShouldBlur0 = nullptr;
    }
    if (g_hookShouldBlur1) {
        g_hookShouldBlur1->unhook();
        HyprlandAPI::removeFunctionHook(g_handle, g_hookShouldBlur1);
        g_hookShouldBlur1 = nullptr;
    }
    if (g_hookDrawBorder) {
        g_hookDrawBorder->unhook();
        HyprlandAPI::removeFunctionHook(g_handle, g_hookDrawBorder);
        g_hookDrawBorder = nullptr;
    }
    if (g_hookDrawShadow) {
        g_hookDrawShadow->unhook();
        HyprlandAPI::removeFunctionHook(g_handle, g_hookDrawShadow);
        g_hookDrawShadow = nullptr;
    }
    if (g_hyprctlCmd) {
        HyprlandAPI::unregisterHyprCtlCommand(g_handle, g_hyprctlCmd);
        g_hyprctlCmd.reset();
    }
    HyprlandAPI::removeLuaFunction(g_handle, "anserin", "infzoom");
    g_cams.clear();
}
