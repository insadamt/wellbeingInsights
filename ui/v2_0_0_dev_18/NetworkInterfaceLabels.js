.pragma library

function status(code) {
    return ({up: "Link up", down: "Link down", absent: "Unavailable", unknown: "Status unavailable"})[code] ?? "Status unavailable";
}
function kind(code) {
    return ({wifi: "Wi-Fi", ethernet: "Ethernet", loopback: "Loopback", bridge: "Bridge",
              veth: "Virtual Ethernet", wireguard: "WireGuard", tun: "Tunnel", virtual: "Virtual"})[code] ?? code ?? "Unknown";
}
