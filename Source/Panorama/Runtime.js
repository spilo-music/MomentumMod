"use strict";

function createRuntime(layouts) {
    const screen = layouts["pages/loading-screen"];
    const index = new Map();
    const events = new Map();
    const variables = {};
    let mode, data, handler;

    function find(node, id) {
        if (node.id === id) return node;
        for (const child of node.children) {
            const result = find(child, id);
            if (result) return result;
        }
    }

    function dispatch(name, ...args) {
        for (const callback of events.get(name) || []) callback(...args);
    }

    function register(name, callback) {
        if (!events.has(name)) events.set(name, []);
        events.get(name).push(callback);
    }

    function bind(node) {
        if (node.id) index.set("#" + node.id, node);
        node.visible = node.style.visibility !== "collapse";
        node.SetImage = source => {
            node.image = source;
            dispatch((source ? "PanelLoaded" : "ImageFailedLoad") + node.id);
        };
        node.children.forEach(bind);
    }

    bind(screen);
    const $ = id => index.get(id);
    const set = (key, value) => { variables[key] = value; };
    $.GetContextPanel = () => ({SetDialogVariable: set, SetDialogVariableInt: set});
    $.RegisterForUnhandledEvent = register;
    $.RegisterEventHandler = (name, node, callback) => register(name + node.id, callback);
    $.LocalizeSafe = value => value;
    $.Localize = key => key === "#MapInfo_Type_Linear" ? "Linear" : "Staged";

    const GameModeAPI = {
        GetCurrentGameMode: () => mode,
        GetRandomTipForGameMode: () => mode === "Surf" ?
            "Hold the strafe key toward the ramp and steer with your mouse." :
            "Hold jump and alternate your strafes while turning in the air."
    };
    const MapCacheAPI = {GetCurrentMapData: () => data};
    const modules = {
        "util/module-helpers": {PanelHandler: () => Type => { handler = new Type(); }},
        "common/leaderboard": {getNumStages: info => info.stages, getNumBonuses: info => info.bonuses},
        "../common/maps": {getTier: info => info.tier, getAuthorNames: info => info.author}
    };

    function mount(run) {
        run({}, name => modules[name], $, GameModeAPI, MapCacheAPI);
        if (!handler || !events.has("MapCache_MapLoad")) throw Error("Loading handler missing");
    }

    function length(value, size, other, fallback) {
        if (!value) return fallback;
        if (value.endsWith("px")) return parseFloat(value);
        if (value.endsWith("%")) return size * parseFloat(value) / 100;
        if (value.includes("-percentage(")) return other * parseFloat(value.split("(")[1]) / 100;
        return fallback;
    }

    function margins(style) {
        const a = (style.margin || "0").split(/\s+/).map(parseFloat);
        return ["top", "right", "bottom", "left"].map((side, i) =>
            parseFloat(style["margin-" + side] || a[i] || a[i % 2] || a[0]) || 0);
    }

    function layout(node, bounds, output) {
        if (!node.visible) return;
        const {x,y,w,h} = bounds;
        if (node.id) output[node.id] = {...bounds, style:node.style, type:node.type};
        const flow = node.style["flow-children"];
        const down = flow === "down", right = flow === "right";
        const children = node.children.filter(child => child.visible);
        let free = down ? h : w, weights = 0;
        const boxes = children.map(child => {
            const s = child.style;
            const [t,r,b,l] = margins(s);
            const font = parseFloat(s["font-size"]) || 16;
            const natural = child.type === "Label" ? font*1.25+t+b : h;
            const height = length(s.height,h,w,natural);
            const width = length(s.width,w,height,w);
            const fill = /^fill-parent-flow\(([.0-9]+)\)/.exec((down ? s.height : s.width) || "");
            const weight = fill ? Number(fill[1]) : 0;
            weights += weight;
            if (!weight) free -= down ? height : width;
            return {child,t,r,b,l,width,height,weight};
        });
        let cursor = 0;
        for (const box of boxes) {
            const {child,t,r,b,l,weight} = box;
            const s = child.style;
            const share = weights ? Math.max(free,0)*weight/weights : 0;
            const width = weight && right ? share : !down && !right && weight ? Math.max(0,w-cursor) : box.width;
            const height = weight && down ? share : box.height;
            const dx = right ? cursor : s["horizontal-align"] === "right" ? w-width :
                s["horizontal-align"] === "center" ? (w-width)/2 : 0;
            const dy = down ? cursor : s["vertical-align"] === "bottom" ? h-height :
                s["vertical-align"] === "center" ? (h-height)/2 : 0;
            layout(child,{x:x+dx+l,y:y+dy+t,w:Math.max(0,width-l-r),h:Math.max(0,height-t-b)},output);
            if (down || right || child.type === "Panel") cursor += down ? height : width;
        }
    }

    function loading(name, profile, uploading, info) {
        mode = profile;
        data = info ? {staticData:{...info,name,thumbnail:{large:name}}} : null;
        dispatch("UnloadLoadingScreenAndReinit");
        dispatch("MapCache_MapLoad",name);
        const result = {};
        layout(screen,{x:0,y:0,w:1920,h:1080},result);
        const strings = {
            MapName:variables.mapname, Author:variables.author, TierAndType:profile,
            StageCount:variables.stageCount + " stages", BonusCount:"1 bonus",
            BonusesCount:variables.bonusCount + " bonuses", GameModeTip:variables.tip,
            ProgressStatusText:uploading ? "Preparing Metal buffers" : "Loading map",
            PercentText:uploading ? "2 / 2" : "1 / 2"
        };
        for (const id of Object.keys(result)) result[id].text = strings[id] || "";
        return result;
    }

    function collect(node, match, list = []) {
        if (node.disabled === "true") return list;
        const action = match(node.onactivate || "");
        if (action) list.push(action);
        for (const child of node.children) collect(child, match, list);
        return list;
    }

    function navigation() {
        const page = layouts["pages/main-menu/main-menu"];
        const bar = find(page,"MainMenuNavBar");
        const top = find(bar,"MainMenuTopButtons");
        const side = find(page,"MainMenuOptionListRight");
        const actions = {
            MapSelection:"Maps",Learn:"Learn",Settings:"Settings",LobbyDrawer:"Lobby",AboutDrawer:"Updates"
        };
        function buttons(node, span, vertical) {
            const result = [];
            for (const button of node.children) {
                if (button.type !== "RadioButton" || button.disabled === "true") continue;
                const route = /(?:navigateToPage|extendAndNavigateToTab)\('([\w]+)'/.exec(button.onactivate || "");
                if (!route || !actions[route[1]]) continue;
                const size = length(button.style[vertical ? "height" : "width"],span,span,span);
                result.push({action:actions[route[1]], id:button.id, size:size/1.5,
                    padding:(parseFloat(button.style.padding)||0)/1.5});
            }
            return result;
        }
        const pages = {MouseSubSection:"Game", KeybindSubSection:"Controls", VideoSettings:"Video",
                       OnlineSettings:"Network", InterfaceSettings:"HUD"};
        const settings = collect(layouts["pages/settings/settings"], code => {
            const route = /^SettingsHandler\.navigateTo(?:Tab|Subsection)\('\w+'(?:,\s*'\w+')?\)/.exec(code);
            if (!route) return null;
            const target = route[0].split("'").slice(-2)[0];
            return pages[target];
        });
        const replay = collect(layouts["hud/replay-controls"], code => {
            if (code === "ReplayControlsHandler.showGoToTickDialog()") return "SelectTick";
            const call = /^MomentumReplayAPI\.(GoToStart|GoToPreviousChapter|GoToPreviousTick|PlayPause|GoToNextTick|GoToNextChapter)\(\)$/.exec(code);
            return call && call[1];
        });
        return {settings,replay,top:buttons(top,parseFloat(bar.style.height),false),
                side:buttons(side.children[0],parseFloat(side.style.width),true)};
    }
    return {mount,loading,navigation};
}
