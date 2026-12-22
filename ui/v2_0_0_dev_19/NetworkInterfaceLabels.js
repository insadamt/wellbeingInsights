.pragma library

function kind(code) {
    return ({wifi: "Wi-Fi", ethernet: "Ethernet", loopback: "Loopback", bridge: "Bridge",
              veth: "Virtual Ethernet", wireguard: "WireGuard", tun: "Tunnel", virtual: "Virtual"})[code] ?? code ?? "Unknown";
}
