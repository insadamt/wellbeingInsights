// Offscreen lifecycle stress probe; real plugin/helper, synthetic source, and no live shell configuration.
import QtQuick
import Quickshell
import qs.Common
import qs.DCommon.Common
import "Plugin" as Plugin

ShellRoot {
    id: root
    property int stage: 0
    property int iteration: 0
    property var view: null
    property var surface: null
    property double started: 0
    property double ready: -1
    property var timings: []
    property var helperCounts: ({})
    readonly property string today: Qt.formatDateTime(new Date(),"yyyy-MM-dd")
    QtObject {
        id: service
        property var controller: null
        signal pluginDataChanged(string pluginId)
        function setGlobalVar(id,name,value) {controller=value;}
        function getGlobalVar(id,name,fallback) {return controller ?? fallback;}
        function loadPluginState(id,key,fallback) {return {kind:"day",anchor:root.today};}
        function savePluginState(id,key,value) {}
    }
    Plugin.InsightsDaemon {id:daemon;pluginId:"wellbeingInsights";pluginService:service}
    FloatingWindow {
        id: dash; visible:false;implicitWidth:680;implicitHeight:700
        Plugin.InsightsTab {anchors.fill:parent;pluginId:"wellbeingInsights";pluginService:service;live:dash.visible}
    }
    Component.onCompleted: {Style.theme=Theme;Style.settings=SettingsData;}
    function locate(item) {
        if(!item)return null;
        if(typeof item.queryKey === "string")return item;
        for(const child of item.children || []) {const found=locate(child);if(found)return found;}
        return null;
    }
    function open() {root.started=Date.now();root.ready=-1;daemon.openWindow();root.surface=daemon.independentWindow;root.view=locate(root.surface?.contentItem);root.stage=2;inspect();}
    function inspect() {
        if(root.stage!==2)return;
        if(!root.view) {root.surface=daemon.independentWindow;root.view=locate(root.surface?.contentItem);}
        if(root.view?.live && root.view.report && !root.view.overviewLoading && root.ready<0)root.ready=Date.now()-root.started;
    }
    Connections {
        target:daemon
        function onBusyChanged() {if(daemon.busy){const op=daemon.activeTask.request.operation;root.helperCounts[op]=(root.helperCounts[op] || 0)+1;}}
    }
    Connections {target:root.view;ignoreUnknownSignals:true;function onReportChanged(){root.inspect();}function onOverviewLoadingChanged(){root.inspect();}}
    Connections {
        target:root.surface?.contentItem?.Window.window ?? null
        function onFrameSwapped() {
            root.inspect();
            if(root.stage!==2 || root.ready<0)return;
            root.timings.push({ready:root.ready,frame:Date.now()-root.started});
            root.iteration++;daemon.closeWindow();root.view=null;root.surface=null;
            if(root.iteration%10===0) {
                const apps={};for(let index=0;index<30;index++)apps["app"+index]=120+(index===0?root.iteration:0);
                daemon.enqueue({operation:"ingest",today:root.today,days:[{date:root.today,active:3600+root.iteration,apps:apps}]},"ingest");
            }
            root.stage=3;pause.interval=root.iteration%20===0?200:50;pause.restart();
        }
    }
    Timer {id:pause;onTriggered:{
        if(root.iteration===100 && (daemon.busy || daemon.pending.length || daemon.results.today.current.total!==3700)){pause.restart();return;}
        if(root.iteration%20===0)console.warn("RESOURCE_SAMPLE",root.iteration,JSON.stringify(root.helperCounts));
        if(root.iteration<100)root.open();
        else {console.warn("RESOURCE_TIMINGS",JSON.stringify(root.timings));console.warn("RESOURCE_HELPERS",JSON.stringify(root.helperCounts));Qt.quit();}
    }}
    Timer {interval:10;running:true;repeat:true;onTriggered:{
        if(root.stage===0 && daemon.results.today && !daemon.busy && !daemon.pending.length){root.stage=1;settle.start();}
        root.inspect();
    }}
    Timer {id:settle;interval:500;onTriggered:root.open()}
    Timer {interval:60000;running:true;onTriggered:{console.error("RESOURCE_TIMEOUT",root.stage,daemon.errorMessage);Qt.exit(1);}}
}
