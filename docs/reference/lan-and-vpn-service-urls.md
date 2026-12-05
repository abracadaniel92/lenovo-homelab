# 📡 LAN & VPN — quick links

Last checked: never (verify against live, then set the date; the weekly review flags this line when it is older than 90 days)

> Swap **`192.168.1.97`** for your ThinkCentre’s LAN IP when needed.

---

## 🏠 Over LAN / VPN

| | Service | URL |
| :---: | :--- | :--- |
| 📊 | **Uptime Kuma** | `http://192.168.1.97:3001` |
| 🏠 | **Homepage** | `http://192.168.1.97:3002` |
| 📚 | **Kiwix** | `http://192.168.1.97:8089` |
| 📄 | **Stirling PDF** | `http://192.168.1.97:8095` |
| 📝 | **Outline** | `http://192.168.1.97:8098` |
| 🏡 | **Home Assistant** | `http://192.168.1.97:8123` |
| 🐳 | **Portainer** | `http://192.168.1.97:9000` |
| 🔒 | **Portainer** *(HTTPS)* | `https://192.168.1.97:9443` |
| 🖥️ | **Cockpit** *(VMs)* | `https://192.168.1.97:9090` |
| 🪟 | **Windows VM** *(RDP)* | LAN: `192.168.1.112`; VPN: `ssh -p 223 -N -L 3390:10.77.0.10:3389 goce@10.8.0.1` then `localhost:3390` |
| 🔐 | **Authentik** | `http://192.168.1.97:9091` |

---

## 🔌 Localhost only *(on the server)*

| | Service | URL |
| :---: | :--- | :--- |
| 🔧 | **ADB** | `http://127.0.0.1:5555` |
| 🤖 | **Clawdbot** | `http://127.0.0.1:18789` |
