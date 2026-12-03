// Forwards compositor pointer and monitor events to the private Digital Activity screen collector.
// Built against the running Hyprland headers. The compositor hook never writes activity to disk.

#include <hyprland/src/Compositor.hpp>
#include <hyprland/src/desktop/state/FocusState.hpp>
#include <hyprland/src/event/EventBus.hpp>
#include <hyprland/src/managers/SessionLockManager.hpp>
#include <hyprland/src/managers/eventLoop/EventLoopManager.hpp>
#include <hyprland/src/managers/input/InputManager.hpp>
#include <hyprland/src/output/Monitor.hpp>
#include <hyprland/src/plugins/PluginAPI.hpp>
#include <hyprland/src/state/MonitorState.hpp>
#include <aquamarine/output/Output.hpp>

#include <chrono>
#include <cstdlib>
#include <cstring>
#include <format>
#include <stdexcept>
#include <string>
#include <string_view>
#include <sys/socket.h>
#include <sys/un.h>
#include <unistd.h>
#include <vector>

using namespace std::chrono_literals;

namespace {
    constexpr auto HEARTBEAT = 1s;
    int socketFd = -1;
    sockaddr_un receiver{};
    socklen_t receiverLength = 0;
    bool receiverPresent = false;
    SP<CEventLoopTimer> heartbeat;
    std::vector<CHyprSignalListener> listeners;
    unsigned long long sequence = 0;
    std::chrono::steady_clock::time_point lastActivity{};

    std::string hex(std::string_view input) {
        constexpr auto digits = "0123456789abcdef";
        std::string result;
        for (unsigned char c : input.substr(0, 256)) {
            result += digits[c >> 4];
            result += digits[c & 15];
        }
        return result;
    }

    bool awake() {
        return g_pCompositor && g_pCompositor->m_sessionActive
            && g_pSessionLockManager && !g_pSessionLockManager->isSessionLocked();
    }

    void send(std::string_view payload) {
        if (!receiverPresent)
            return;
        const auto at = std::chrono::duration_cast<std::chrono::microseconds>(
            std::chrono::steady_clock::now().time_since_epoch()).count();
        const auto header = std::format("1\t{}\t{}\t", ++sequence, at);
        iovec parts[] = {{const_cast<char*>(header.data()), header.size()},
                         {const_cast<char*>(payload.data()), payload.size()}};
        msghdr message{};
        message.msg_name = &receiver;
        message.msg_namelen = receiverLength;
        message.msg_iov = parts;
        message.msg_iovlen = 2;
        sendmsg(socketFd, &message, MSG_DONTWAIT | MSG_NOSIGNAL);
    }

    void pointer(char event, const Vector2D& position) {
        if (receiverPresent && awake())
            send(std::format("{}\t{:.3f}\t{:.3f}", event, position.x, position.y));
    }

    void activity() {
        const auto now = std::chrono::steady_clock::now();
        if (receiverPresent && awake() && now - lastActivity >= 200ms) {
            lastActivity = now;
            send("A");
        }
    }

    void snapshot() {
        receiverPresent = access(receiver.sun_path, F_OK) == 0;
        if (!receiverPresent)
            return;
        auto focused = Desktop::focusState()->monitor();
        const auto active = awake() && g_pInputManager;
        const auto pointer = active ? g_pInputManager->getMouseCoordsInternal() : Vector2D{};
        auto payload = std::format("S\t{}\t{}\t{:.3f}\t{:.3f}", int(active),
                                   focused ? hex(focused->m_name) : "", pointer.x, pointer.y);
        for (const auto& monitor : State::monitorState()->allMonitors()) {
            if (!monitor || !monitor->m_output || monitor->m_isUnsafeFallback || monitor->m_output->nonDesktop)
                continue;
            const auto& output = monitor->m_output;
            payload += std::format("\n{}\t{}\t{}\t{}\t{}\t{}\t{}\t{}\t{}\t{}\t{}\t{}\t{}\t{}\t{}\t{}\t{}",
                hex(monitor->m_name), hex(monitor->m_shortDescription), hex(output->make),
                hex(output->model), hex(output->serial), monitor->m_position.x, monitor->m_position.y,
                monitor->m_size.x, monitor->m_size.y, monitor->m_pixelSize.x, monitor->m_pixelSize.y,
                output->physicalSize.x, output->physicalSize.y, monitor->m_refreshRate,
                monitor->m_scale, unsigned(monitor->m_transform),
                (monitor->enabled() && monitor->m_dpmsStatus ? 1 : 0) | (monitor->isMirror() ? 2 : 0));
        }
        send(payload);
    }

    void openReceiver() {
        const char* run = std::getenv("XDG_RUNTIME_DIR");
        const char* instance = std::getenv("HYPRLAND_INSTANCE_SIGNATURE");
        if (!run || !instance)
            throw std::runtime_error("Digital Activity needs the Hyprland session environment");
        // Only a process in the session's private runtime directory can bind this receiver.
        const std::string path = std::format("{}/digital-activity-{}.sock", run, std::string_view(instance).substr(std::strlen(instance) > 24 ? std::strlen(instance) - 24 : 0));
        if (path.size() >= sizeof(receiver.sun_path))
            throw std::runtime_error("Digital Activity socket path is too long");
        receiver.sun_family = AF_UNIX;
        std::memcpy(receiver.sun_path, path.c_str(), path.size() + 1);
        receiverLength = offsetof(sockaddr_un, sun_path) + path.size() + 1;
        socketFd = socket(AF_UNIX, SOCK_DGRAM | SOCK_NONBLOCK | SOCK_CLOEXEC, 0);
        if (socketFd < 0)
            throw std::runtime_error("Digital Activity could not open its event socket");
    }
}

APICALL EXPORT std::string PLUGIN_API_VERSION() {
    return HYPRLAND_API_VERSION;
}

APICALL EXPORT PLUGIN_DESCRIPTION_INFO PLUGIN_INIT(HANDLE) {
    if (std::string_view(__hyprland_api_get_hash()) != __hyprland_api_get_client_hash())
        throw std::runtime_error("Rebuild Digital Activity against this Hyprland version");

    openReceiver();
    auto& events = Event::bus()->m_events;
    listeners.push_back(events.input.mouse.move.listen([](Vector2D, Event::SCallbackInfo&) {
        if (receiverPresent)
            pointer('M', g_pInputManager->getMouseCoordsInternal());
    }));
    listeners.push_back(events.input.mouse.button.listen([](const IPointer::SButtonEvent& event, Event::SCallbackInfo&) {
        if (receiverPresent && event.state == WL_POINTER_BUTTON_STATE_PRESSED)
            pointer('C', g_pInputManager->getMouseCoordsInternal());
    }));
    listeners.push_back(events.input.keyboard.key.listen([](const IKeyboard::SKeyEvent&, Event::SCallbackInfo&) {
        activity();
    }));
    listeners.push_back(events.input.mouse.axis.listen([](const IPointer::SAxisEvent&, Event::SCallbackInfo&) {
        activity();
    }));
    listeners.push_back(events.monitor.focused.listen([](const PHLMONITOR& monitor) {
        if (receiverPresent && awake())
            send(std::format("F\t{}", monitor ? hex(monitor->m_name) : ""));
    }));
    listeners.push_back(events.monitor.layoutChanged.listen([] { snapshot(); }));
    heartbeat = makeShared<CEventLoopTimer>(HEARTBEAT, [](SP<CEventLoopTimer> timer, void*) {
        snapshot();
        timer->updateTimeout(HEARTBEAT);
    }, nullptr);
    g_pEventLoopManager->addTimer(heartbeat);

    return {"digital-activity-screens", "Private compositor events for Digital Activity", "Digital Activity", "1"};
}

APICALL EXPORT void PLUGIN_EXIT() {
    listeners.clear();
    if (heartbeat) {
        g_pEventLoopManager->removeTimer(heartbeat);
        heartbeat.reset();
    }
    if (socketFd >= 0)
        close(socketFd);
    socketFd = -1;
}
