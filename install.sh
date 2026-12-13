#!/bin/bash

# Xray VMess One-Key Installer
# Adapted for Xray-core with VMess (TCP)

RED="\033[31m"
GREEN="\033[32m"
YELLOW="\033[33m"
PLAIN="\033[0m"

# root 检查与权限变量
IS_ROOT=false
[[ $EUID -eq 0 ]] && IS_ROOT=true
OS_NAME="$(uname -s)"
IS_MACOS=false
[[ "$OS_NAME" == "Darwin" ]] && IS_MACOS=true

if $IS_MACOS; then
    XRAY_BIN_DIR="$HOME/.local/bin"
    XRAY_BIN_PATH="${XRAY_BIN_DIR}/xray"
    XRAY_ETC_DIR="$HOME/.local/share/xray"
    XRAY_LOG_DIR="$HOME/.local/state/xray/log"
    XRAY_SHORTCUT_PATH="${XRAY_BIN_DIR}/xr"
    LAUNCHD_FILE="$HOME/Library/LaunchAgents/com.xray.service.plist"
    CADDY_BIN_PATH="${XRAY_BIN_DIR}/caddy"
    CADDY_ETC_DIR="${XRAY_ETC_DIR}/caddy"
    CADDY_DATA_DIR="${XRAY_ETC_DIR}/caddy-data"
    CADDY_LOG_DIR="${XRAY_LOG_DIR}"
    CADDY_LAUNCHD_FILE="$HOME/Library/LaunchAgents/com.xray.caddy.service.plist"
elif $IS_ROOT; then
    XRAY_BIN_DIR="/usr/local/bin"
    XRAY_BIN_PATH="${XRAY_BIN_DIR}/xray"
    XRAY_ETC_DIR="/usr/local/etc/xray"
    XRAY_LOG_DIR="/var/log/xray"
    XRAY_SHORTCUT_PATH="${XRAY_BIN_DIR}/xr"
    SYSTEMD_FILE="/etc/systemd/system/xray.service"
    SYSTEMCTL_CMD="systemctl"
    CADDY_BIN_PATH="${XRAY_BIN_DIR}/caddy"
    CADDY_ETC_DIR="${XRAY_ETC_DIR}/caddy"
    CADDY_DATA_DIR="/usr/local/share/xray-caddy"
    CADDY_LOG_DIR="${XRAY_LOG_DIR}"
    CADDY_SERVICE_NAME="xray-caddy"
    CADDY_SYSTEMD_FILE="/etc/systemd/system/${CADDY_SERVICE_NAME}.service"

    if [[ -f /etc/openwrt_release ]]; then
        XRAY_BIN_DIR="/usr/bin"
        XRAY_BIN_PATH="${XRAY_BIN_DIR}/xray"
        XRAY_ETC_DIR="/etc/xray"
        XRAY_SHORTCUT_PATH="${XRAY_BIN_DIR}/xr"
        CADDY_BIN_PATH="${XRAY_BIN_DIR}/caddy"
        CADDY_ETC_DIR="${XRAY_ETC_DIR}/caddy"
        CADDY_DATA_DIR="${XRAY_ETC_DIR}/caddy-data"
    fi
else
    XRAY_BIN_DIR="$HOME/.local/bin"
    XRAY_BIN_PATH="${XRAY_BIN_DIR}/xray"
    XRAY_ETC_DIR="$HOME/.local/share/xray"
    XRAY_LOG_DIR="$HOME/.local/state/xray/log"
    XRAY_SHORTCUT_PATH="${XRAY_BIN_DIR}/xr"
    SYSTEMD_FILE="$HOME/.config/systemd/user/xray.service"
    SYSTEMCTL_CMD="systemctl --user"
    CADDY_BIN_PATH="${XRAY_BIN_DIR}/caddy"
    CADDY_ETC_DIR="${XRAY_ETC_DIR}/caddy"
    CADDY_DATA_DIR="${XRAY_ETC_DIR}/caddy-data"
    CADDY_LOG_DIR="${XRAY_LOG_DIR}"
    CADDY_SERVICE_NAME="xray-caddy"
    CADDY_SYSTEMD_FILE="$HOME/.config/systemd/user/${CADDY_SERVICE_NAME}.service"
fi

XRAY_CONFIG_FILE="${XRAY_ETC_DIR}/config.json"
XRAY_SHARE_LINK_FILE="${XRAY_ETC_DIR}/share_link.txt"
CADDY_CONFIG_FILE="${CADDY_ETC_DIR}/Caddyfile"
DOMAINS_FILE="${CADDY_ETC_DIR}/domains.txt"
CADDY_EMAIL_FILE="${CADDY_ETC_DIR}/acme_email.txt"
SCRIPT_SOURCE_PATH=""
if [[ -n "${BASH_SOURCE[0]:-}" && -f "${BASH_SOURCE[0]}" ]]; then
    SCRIPT_SOURCE_PATH="$(cd "$(dirname "${BASH_SOURCE[0]}")" 2>/dev/null && pwd)/$(basename "${BASH_SOURCE[0]}")"
fi

check_root() {
    if ! $IS_ROOT; then
        echo -e "${YELLOW}Warning: Running as non-root user. Installation will be local to your home directory.${PLAIN}"
    fi
}

install_dependencies() {
    echo -e "${YELLOW}Installing dependencies...${PLAIN}"
    if $IS_MACOS; then
        for cmd in curl unzip jq; do
            if ! command -v "$cmd" >/dev/null 2>&1; then
                if [[ "$cmd" == "jq" ]]; then
                    echo -e "${RED}Error: Dependency 'jq' not found. Please install it with: brew install jq${PLAIN}"
                else
                    echo -e "${RED}Error: Dependency '$cmd' not found. Please install it manually.${PLAIN}"
                fi
                exit 1
            fi
        done
        if ! command -v wget >/dev/null 2>&1; then
            echo -e "${YELLOW}Warning: 'wget' not found. 'xr' shortcut will be created with curl.${PLAIN}"
        fi
        if ! command -v qrencode >/dev/null 2>&1; then
            echo -e "${YELLOW}Warning: 'qrencode' not found. QR code display will be skipped.${PLAIN}"
        fi
        echo -e "${GREEN}Dependencies check completed.${PLAIN}"
        return
    fi

    if $IS_ROOT; then
        if [[ -f /etc/debian_version ]]; then
            apt-get update
            apt-get install -y curl wget tar unzip jq net-tools qrencode procps gawk openssl ca-certificates
        elif [[ -f /etc/redhat-release ]]; then
            yum install -y curl wget tar unzip jq net-tools qrencode procps openssl ca-certificates
        elif [[ -f /etc/openwrt_release ]] || [[ -f /etc/opkg.conf ]]; then
            opkg update
            opkg install bash curl wget-ssl unzip jq ca-bundle net-tools-netstat qrencode
        elif [[ -f /etc/alpine-release ]]; then
            apk update
            apk add bash curl wget tar unzip jq util-linux net-tools qrencode openssl ca-certificates
        else
            echo -e "${RED}Unsupported OS for automatic dependency installation. Please install manually.${PLAIN}"
        fi
    else
        echo -e "${YELLOW}Non-root mode: Checking for required dependencies...${PLAIN}"
        for cmd in curl wget tar unzip jq qrencode; do
            if ! command -v $cmd >/dev/null 2>&1; then
                if [[ "$cmd" == "qrencode" ]]; then
                    echo -e "${YELLOW}Warning: 'qrencode' not found. QR code display will be skipped.${PLAIN}"
                else
                    echo -e "${RED}Error: Dependency '$cmd' not found. Please install it manually.${PLAIN}"
                    exit 1
                fi
            fi
        done
        echo -e "${GREEN}Dependencies check completed.${PLAIN}"
    fi
}

install_xray_core() {
    echo -e "${YELLOW}Downloading Xray-core...${PLAIN}"
    # Get latest release version
    LATEST_VER=$(curl -s https://api.github.com/repos/opengaoling/xray-vmess/releases/latest | jq -r .tag_name)
    if [[ -z "$LATEST_VER" ]]; then
        echo -e "${RED}Failed to fetch latest Xray version.${PLAIN}"
        exit 1
    fi
    
    echo -e "${GREEN}Latest version: ${LATEST_VER}${PLAIN}"
    
    ARCH=$(uname -m)
    OS_ASSET="linux"
    if $IS_MACOS; then
        OS_ASSET="macos"
    fi
    case $ARCH in
        x86_64) ARCH="64" ;;
        aarch64|arm64) ARCH="arm64-v8a" ;;
        *) echo -e "${RED}Unsupported architecture: $ARCH${PLAIN}"; exit 1 ;;
    esac

    DOWNLOAD_URL="https://github.com/opengaoling/xray-vmess/releases/download/${LATEST_VER}/Xray-${OS_ASSET}-${ARCH}.zip"
    
    mkdir -p /tmp/xray
    if command -v wget >/dev/null 2>&1; then
        wget -O /tmp/xray/xray.zip "$DOWNLOAD_URL"
    else
        curl -fL -o /tmp/xray/xray.zip "$DOWNLOAD_URL"
    fi
    
    if [[ $? -ne 0 ]]; then
        echo -e "${RED}Download failed.${PLAIN}"
        exit 1
    fi

    unzip -o /tmp/xray/xray.zip -d /tmp/xray
    mkdir -p "$XRAY_BIN_DIR"
    mv /tmp/xray/xray "$XRAY_BIN_PATH"
    chmod +x "$XRAY_BIN_PATH"
    rm -rf /tmp/xray
    
    mkdir -p "$XRAY_ETC_DIR"
    mkdir -p "$XRAY_LOG_DIR"
}

generate_config() {
    echo -e "${YELLOW}Generating configuration...${PLAIN}"

    # Generate VMess TCP Port
    echo -e "${YELLOW}Generating random high port for VMess TCP (50000+)...${PLAIN}"
    VMESS_PORT=$(random_free_port)
    echo -e "Using VMess TCP Port: ${GREEN}${VMESS_PORT}${PLAIN}"

    # Generate VMess WS Port
    echo -e "${YELLOW}Generating random high port for VMess WS (50000+)...${PLAIN}"
    while true; do
        VMESS_WS_PORT=$(random_free_port)
        if [[ "$VMESS_WS_PORT" -eq "$VMESS_PORT" ]]; then continue; fi
        break
    done
    echo -e "Using VMess WS Port: ${GREEN}${VMESS_WS_PORT}${PLAIN}"
    
    # Generate VMess UUID
    VMESS_UUID=$($XRAY_BIN_PATH uuid)

    # Generate VMess WS path
    VMESS_WS_PATH="/vmess_$($XRAY_BIN_PATH uuid | tr -d '-' | head -c 8)"

    cat > "$XRAY_CONFIG_FILE" <<EOF
{
  "log": {
    "loglevel": "none",
    "access": "${XRAY_LOG_DIR}/access.log",
    "error": "${XRAY_LOG_DIR}/error.log"
  },
  "inbounds": [
    {
      "port": $VMESS_PORT,
      "protocol": "vmess",
      "settings": {
        "clients": [
          {
            "id": "$VMESS_UUID",
            "alterId": 0
          }
        ]
      },
      "sniffing": {
        "enabled": true,
        "destOverride": [
          "http",
          "tls",
          "quic"
        ]
      }
    },
    {
      "port": $VMESS_WS_PORT,
      "protocol": "vmess",
      "settings": {
        "clients": [
          {
            "id": "$VMESS_UUID",
            "alterId": 0
          }
        ]
      },
      "streamSettings": {
        "network": "ws",
        "wsSettings": {
          "path": "${VMESS_WS_PATH}"
        }
      },
      "sniffing": {
        "enabled": true,
        "destOverride": [
          "http",
          "tls",
          "quic"
        ]
      }
    }
  ],
  "outbounds": [
    {
      "protocol": "freedom",
      "tag": "direct"
    },
    {
      "protocol": "blackhole",
      "tag": "block"
    }
  ]
}
EOF
}

setup_service() {
    echo -e "${YELLOW}Setting up Service...${PLAIN}"
    
    if $IS_MACOS; then
        mkdir -p "$(dirname "$LAUNCHD_FILE")"
        cat > "$LAUNCHD_FILE" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key>
    <string>com.xray.service</string>
    <key>ProgramArguments</key>
    <array>
        <string>${XRAY_BIN_PATH}</string>
        <string>run</string>
        <string>-config</string>
        <string>${XRAY_CONFIG_FILE}</string>
    </array>
    <key>RunAtLoad</key>
    <true/>
    <key>KeepAlive</key>
    <true/>
    <key>StandardOutPath</key>
    <string>${XRAY_LOG_DIR}/launchd.log</string>
    <key>StandardErrorPath</key>
    <string>${XRAY_LOG_DIR}/launchd.err</string>
</dict>
</plist>
EOF
        launchctl unload -w "$LAUNCHD_FILE" >/dev/null 2>&1 || true
        launchctl load -w "$LAUNCHD_FILE"
    elif $IS_ROOT && [[ -f /etc/openwrt_release ]]; then
        cat > "/etc/init.d/xray" <<EOF
#!/bin/sh /etc/rc.common
START=99
STOP=10
USE_PROCD=1

PROG=$XRAY_BIN_PATH
CONF=$XRAY_CONFIG_FILE

start_service() {
	procd_open_instance
	procd_set_param command "\$PROG" run -config "\$CONF"
	procd_set_param respawn
	procd_set_param stdout 1
	procd_set_param stderr 1
	procd_set_param user root
	procd_close_instance
}
EOF
        chmod +x /etc/init.d/xray
        /etc/init.d/xray enable
        /etc/init.d/xray restart
    elif $IS_ROOT && [[ -f /etc/alpine-release ]]; then
        cat > "/etc/init.d/xray" <<EOF
#!/sbin/openrc-run

name="xray"
description="Xray Service"
command="$XRAY_BIN_PATH"
command_args="run -config $XRAY_CONFIG_FILE"
command_background=true
pidfile="/run/xray.pid"

depend() {
    need net
    use dns
}
EOF
        chmod +x /etc/init.d/xray
        rc-update add xray default
        service xray restart
    elif [[ -f /etc/openwrt_release ]] || [[ -f /etc/alpine-release ]]; then
        echo -e "${RED}Error: Non-root service setup is not supported on OpenWrt/Alpine in this script.${PLAIN}"
        echo -e "${YELLOW}Please run as root or set up the service manually.${PLAIN}"
    else
        if ! $IS_ROOT; then
            mkdir -p "$(dirname "$SYSTEMD_FILE")"
        fi
        
        cat > "$SYSTEMD_FILE" <<EOF
[Unit]
Description=Xray Service
Documentation=https://github.com/xtls
After=network.target nss-lookup.target

[Service]
$( $IS_ROOT && echo "User=root" )
$( $IS_ROOT && echo "CapabilityBoundingSet=CAP_NET_ADMIN CAP_NET_BIND_SERVICE" )
$( $IS_ROOT && echo "AmbientCapabilities=CAP_NET_ADMIN CAP_NET_BIND_SERVICE" )
NoNewPrivileges=true
ExecStart=$XRAY_BIN_PATH run -config $XRAY_CONFIG_FILE
Restart=on-failure
RestartPreventExitStatus=23

[Install]
$( $IS_ROOT && echo "WantedBy=multi-user.target" || echo "WantedBy=default.target" )
EOF

        $SYSTEMCTL_CMD daemon-reload
        $SYSTEMCTL_CMD enable xray
        $SYSTEMCTL_CMD restart xray
        
        if ! $IS_ROOT && command -v loginctl >/dev/null 2>&1; then
            echo -e "${YELLOW}Enabling lingering for user $USER...${PLAIN}"
            loginctl enable-linger "$USER" || true
        fi
    fi
}

is_running() {
    if $IS_MACOS; then
        launchctl list com.xray.service >/dev/null 2>&1
        return $?
    elif [[ -f "$SYSTEMD_FILE" ]]; then
        $SYSTEMCTL_CMD is-active xray >/dev/null 2>&1
        return $?
    else
        # OpenWrt / Alpine (check process)
        pgrep -f "xray run" >/dev/null 2>&1
        return $?
    fi
}

create_shortcut() {
    echo -e "${YELLOW}Creating shortcut 'xr'...${PLAIN}"
    mkdir -p "$(dirname "$XRAY_SHORTCUT_PATH")"
    if [[ -f "$SCRIPT_SOURCE_PATH" ]]; then
        if [[ "$SCRIPT_SOURCE_PATH" != "$XRAY_SHORTCUT_PATH" ]]; then
            cp "$SCRIPT_SOURCE_PATH" "$XRAY_SHORTCUT_PATH"
        fi
    elif command -v wget >/dev/null 2>&1; then
        wget -O "$XRAY_SHORTCUT_PATH" https://raw.githubusercontent.com/opengaoling/xray-vmess/main/install.sh
    else
        curl -fL -o "$XRAY_SHORTCUT_PATH" https://raw.githubusercontent.com/opengaoling/xray-vmess/main/install.sh
    fi
    chmod +x "$XRAY_SHORTCUT_PATH"
    echo -e "${GREEN}Shortcut 'xr' created. You can run this script by typing 'xr'.${PLAIN}"
    if ! $IS_ROOT; then
        echo -e "${YELLOW}Note: Since you are not root, please ensure $XRAY_BIN_DIR is in your PATH to use 'xr'.${PLAIN}"
    fi
}

restart_service() {
    echo -e "${YELLOW}Restarting Xray service...${PLAIN}"
    if $IS_MACOS; then
        launchctl unload -w "$LAUNCHD_FILE" >/dev/null 2>&1 || true
        launchctl load -w "$LAUNCHD_FILE"
    elif $IS_ROOT && ([[ -f /etc/openwrt_release ]] || [[ -f /etc/alpine-release ]]); then
        /etc/init.d/xray restart
    else
        $SYSTEMCTL_CMD restart xray
    fi
}

show_info() {
    if [[ ! -f "$XRAY_CONFIG_FILE" ]]; then
        echo -e "${RED}Xray config not found!${PLAIN}"
        return
    fi

    VMESS_UUID=$(jq -r '.inbounds[0].settings.clients[0].id' "$XRAY_CONFIG_FILE")
    VMESS_PORT=$(jq -r '.inbounds[0].port' "$XRAY_CONFIG_FILE")
    VMESS_WS_PORT=$(jq -r '.inbounds[1].port' "$XRAY_CONFIG_FILE")
    VMESS_WS_PATH=$(jq -r '.inbounds[1].streamSettings.wsSettings.path' "$XRAY_CONFIG_FILE")

    # Get IP
    IP=$(curl -s4 -m 5 ifconfig.me || curl -s4 -m 5 api.ip.sb/ip)

    # Get ISP Info (Remark)
    REMARK=$(curl -sm 3 -H "User-Agent: Mozilla/5.0" "https://api.ip.sb/geoip" | tr -d '\n' | awk -F\" '{c="";i="";for(x=1;x<=NF;x++){if($x=="country_code")c=$(x+2);if($x=="isp")i=$(x+2)};if(c&&i)print c"-"i}' | sed 's/ /_/g' || curl -sm 3 -H "User-Agent: Mozilla/5.0" "https://ipapi.co/json" | tr -d '\n' | awk -F\" '{c="";o="";for(x=1;x<=NF;x++){if($x=="country_code")c=$(x+2);if($x=="org")o=$(x+2)};if(c&&o)print c"-"o}' | sed 's/ /_/g' || echo "VPS")
    [[ -z "$REMARK" ]] && REMARK="VPS"

    VMESS_SHARE_LINK=$(printf '%s' "{\"v\":\"2\",\"ps\":\"${REMARK}_vmess\",\"add\":\"${IP}\",\"port\":\"${VMESS_PORT}\",\"id\":\"${VMESS_UUID}\",\"aid\":\"0\",\"scy\":\"aes-128-gcm\",\"net\":\"tcp\",\"type\":\"none\",\"host\":\"\",\"path\":\"\",\"tls\":\"\",\"sni\":\"\",\"alpn\":\"\"}" | base64 | tr -d '\r\n')
    VMESS_LINK="vmess://${VMESS_SHARE_LINK}"

    VMESS_WS_SHARE_LINK=$(printf '%s' "{\"v\":\"2\",\"ps\":\"${REMARK}_vmess_ws\",\"add\":\"${IP}\",\"port\":\"${VMESS_WS_PORT}\",\"id\":\"${VMESS_UUID}\",\"aid\":\"0\",\"scy\":\"aes-128-gcm\",\"net\":\"ws\",\"type\":\"none\",\"host\":\"\",\"path\":\"${VMESS_WS_PATH}\",\"tls\":\"\",\"sni\":\"\",\"alpn\":\"\"}" | base64 | tr -d '\r\n')
    VMESS_WS_LINK="vmess://${VMESS_WS_SHARE_LINK}"

    if command -v qrencode >/dev/null; then
        echo -e "${YELLOW}VMess TCP QR Code:${PLAIN}"
        qrencode -t ANSIUTF8 "${VMESS_LINK}"
        echo -e ""
        echo -e "${YELLOW}VMess WS QR Code:${PLAIN}"
        qrencode -t ANSIUTF8 "${VMESS_WS_LINK}"
        echo -e ""
    fi
    echo -e "-------------vmess TCP Share Link---------------"
    echo -e "${GREEN}${VMESS_LINK}${PLAIN}"
    echo -e "--------------vmess WS Share Link---------------"
    echo -e "${GREEN}${VMESS_WS_LINK}${PLAIN}"

    # Save share links to file
    echo "VMESS: ${VMESS_LINK}" > "$XRAY_SHARE_LINK_FILE"
    echo "VMESS_WS: ${VMESS_WS_LINK}" >> "$XRAY_SHARE_LINK_FILE"

    if [[ -s "$DOMAINS_FILE" ]]; then
        local domain tls_share_link tls_link
        while IFS= read -r domain; do
            [[ -z "$domain" ]] && continue
            tls_share_link=$(printf '%s' "{\"v\":\"2\",\"ps\":\"${REMARK}_ws_tls_${domain}\",\"add\":\"${domain}\",\"port\":\"443\",\"id\":\"${VMESS_UUID}\",\"aid\":\"0\",\"scy\":\"aes-128-gcm\",\"net\":\"ws\",\"type\":\"none\",\"host\":\"${domain}\",\"path\":\"${VMESS_WS_PATH}\",\"tls\":\"tls\",\"sni\":\"${domain}\",\"alpn\":\"\"}" | base64 | tr -d '\r\n')
            tls_link="vmess://${tls_share_link}"

            if command -v qrencode >/dev/null; then
                echo -e ""
                echo -e "${YELLOW}VMess WS+TLS QR Code (${domain}):${PLAIN}"
                qrencode -t ANSIUTF8 "${tls_link}"
            fi
            echo -e "--------vmess WS+TLS Share Link (${domain})--------"
            echo -e "${GREEN}${tls_link}${PLAIN}"
            echo "VMESS_WS_TLS_${domain}: ${tls_link}" >> "$XRAY_SHARE_LINK_FILE"
        done < "$DOMAINS_FILE"
    fi
    echo -e "------------------------------------------------"
}

open_port() {
    local port=$1
    [[ -z "$port" ]] && return

    if $IS_MACOS; then
        echo -e "${YELLOW}macOS detected. Please allow incoming connections for Xray in System Settings > Network > Firewall, or configure pf manually if needed.${PLAIN}"
        return
    fi

    if ! $IS_ROOT; then
        echo -e "${YELLOW}Skipping port opening (requires root). Please ensure port $port is open in your firewall.${PLAIN}"
        return
    fi

    echo -e "${YELLOW}Opening port $port...${PLAIN}"

    if [[ -f /etc/openwrt_release ]]; then
        uci set "firewall.xray_${port}=rule"
        uci set "firewall.xray_${port}.name=xray_${port}"
        uci set "firewall.xray_${port}.src=wan"
        uci set "firewall.xray_${port}.dest_port=${port}"
        uci set "firewall.xray_${port}.proto=tcp"
        uci set "firewall.xray_${port}.target=ACCEPT"
        uci commit firewall
        /etc/init.d/firewall restart
    elif command -v ufw >/dev/null; then
        ufw allow "$port"/tcp
        ufw reload
    elif command -v firewall-cmd >/dev/null; then
        firewall-cmd --zone=public --add-port="$port"/tcp --permanent
        firewall-cmd --reload
    elif command -v iptables >/dev/null; then
        add_iptables_port "$port"
    fi
}

close_port() {
    local port=$1
    [[ -z "$port" ]] && return

    if ! $IS_ROOT; then
        return
    fi

    $IS_MACOS && return

    echo -e "${YELLOW}Closing port $port...${PLAIN}"

    if [[ -f /etc/openwrt_release ]]; then
        uci -q delete "firewall.xray_${port}" || true
        uci -q delete firewall.xray || true
        uci commit firewall
        /etc/init.d/firewall restart
    elif command -v ufw >/dev/null; then
        ufw delete allow "$port"/tcp
        ufw reload
    elif command -v firewall-cmd >/dev/null; then
        firewall-cmd --zone=public --remove-port="$port"/tcp --permanent
        firewall-cmd --reload
    elif command -v iptables >/dev/null; then
        remove_iptables_port "$port"
    fi
}

add_iptables_port() {
    local port=$1
    local reject_line

    if ! iptables -C INPUT -p tcp --dport "$port" -j ACCEPT >/dev/null 2>&1; then
        reject_line=$(iptables -L INPUT -n -v --line-numbers | awk '$4 == "REJECT" {print $1; exit}')
        if [[ -n "$reject_line" ]]; then
            iptables -I INPUT "$reject_line" -p tcp --dport "$port" -j ACCEPT
        else
            iptables -I INPUT -p tcp --dport "$port" -j ACCEPT
        fi
    fi

    persist_iptables_port "$port" add
}

remove_iptables_port() {
    local port=$1

    while iptables -C INPUT -p tcp --dport "$port" -j ACCEPT >/dev/null 2>&1; do
        iptables -D INPUT -p tcp --dport "$port" -j ACCEPT || break
    done

    persist_iptables_port "$port" remove
}

persist_iptables_port() {
    local port=$1
    local action=$2
    local rules_file="${IPTABLES_RULES_FILE:-/etc/iptables/rules.v4}"
    local rule="-A INPUT -p tcp -m tcp --dport ${port} -j ACCEPT"
    local tmp_file

    [[ -z "$port" ]] && return

    if [[ "$action" == "add" ]]; then
        if [[ ! -f "$rules_file" ]]; then
            if command -v iptables-save >/dev/null 2>&1; then
                mkdir -p "$(dirname "$rules_file")"
                iptables-save > "$rules_file"
                validate_iptables_rules_file "$rules_file"
            else
                echo -e "${YELLOW}Warning: iptables-save not found. Port $port is open now but may not persist after reboot.${PLAIN}"
            fi
            return
        fi

        if grep -Fxq -- "$rule" "$rules_file"; then
            return
        fi

        tmp_file=$(mktemp)
        awk -v rule="$rule" '
            !inserted && index($0, "-A INPUT ") == 1 && $0 ~ / -j REJECT/ {
                print rule
                inserted=1
            }
            !inserted && $0 == "COMMIT" {
                print rule
                inserted=1
            }
            { print }
        ' "$rules_file" > "$tmp_file" && mv "$tmp_file" "$rules_file"
        validate_iptables_rules_file "$rules_file"
    elif [[ "$action" == "remove" && -f "$rules_file" ]]; then
        tmp_file=$(mktemp)
        grep -Fvx -- "$rule" "$rules_file" > "$tmp_file" || true
        mv "$tmp_file" "$rules_file"
        validate_iptables_rules_file "$rules_file"
    fi
}

validate_iptables_rules_file() {
    local rules_file=$1

    if command -v iptables-restore >/dev/null 2>&1; then
        if ! iptables-restore --test < "$rules_file" >/dev/null 2>&1; then
            echo -e "${YELLOW}Warning: $rules_file failed iptables-restore validation. Runtime firewall rule was still applied.${PLAIN}"
        fi
    fi

    if command -v systemctl >/dev/null 2>&1 && ! command -v netfilter-persistent >/dev/null 2>&1 && ! systemctl list-unit-files netfilter-persistent.service >/dev/null 2>&1; then
        echo -e "${YELLOW}Warning: netfilter-persistent is not installed. Install iptables-persistent/netfilter-persistent if this system does not load $rules_file on boot.${PLAIN}"
    fi
}

is_caddy_installed() {
    [[ -x "$CADDY_BIN_PATH" ]]
}

is_caddy_running() {
    if $IS_MACOS; then
        launchctl list com.xray.caddy.service >/dev/null 2>&1
        return $?
    elif [[ -n "${CADDY_SYSTEMD_FILE:-}" && -f "$CADDY_SYSTEMD_FILE" ]]; then
        $SYSTEMCTL_CMD is-active "$CADDY_SERVICE_NAME" >/dev/null 2>&1
        return $?
    else
        pgrep -f "caddy run.*${CADDY_CONFIG_FILE}" >/dev/null 2>&1
        return $?
    fi
}

install_caddy() {
    if is_caddy_installed; then
        echo -e "${GREEN}Caddy is already installed: ${CADDY_BIN_PATH}${PLAIN}"
        mkdir -p "$CADDY_ETC_DIR" "$CADDY_DATA_DIR" "$CADDY_LOG_DIR"
        return 0
    fi

    echo -e "${YELLOW}Downloading Caddy...${PLAIN}"
    local latest_tag caddy_ver os_asset arch_asset download_url
    latest_tag=$(curl -sL "https://api.github.com/repos/caddyserver/caddy/releases/latest" | jq -r '.tag_name // empty' 2>/dev/null)
    if [[ -z "$latest_tag" ]]; then
        local effective_url
        effective_url=$(curl -fsSLI -o /dev/null -w '%{url_effective}' "https://github.com/caddyserver/caddy/releases/latest" 2>/dev/null || true)
        latest_tag="${effective_url##*/}"
    fi
    if [[ -z "$latest_tag" || "$latest_tag" == "latest" ]]; then
        echo -e "${RED}Failed to fetch latest Caddy version.${PLAIN}"
        return 1
    fi
    caddy_ver="${latest_tag#v}"
    echo -e "${GREEN}Latest Caddy version: ${latest_tag}${PLAIN}"

    os_asset="linux"
    if $IS_MACOS; then
        os_asset="mac"
    fi

    case "$(uname -m)" in
        x86_64|amd64) arch_asset="amd64" ;;
        aarch64|arm64) arch_asset="arm64" ;;
        *)
            echo -e "${RED}Unsupported architecture for Caddy: $(uname -m)${PLAIN}"
            return 1
            ;;
    esac

    download_url="https://github.com/caddyserver/caddy/releases/download/${latest_tag}/caddy_${caddy_ver}_${os_asset}_${arch_asset}.tar.gz"

    rm -rf /tmp/caddy
    mkdir -p /tmp/caddy
    if command -v wget >/dev/null 2>&1; then
        wget -O /tmp/caddy/caddy.tar.gz "$download_url"
    else
        curl -fL -o /tmp/caddy/caddy.tar.gz "$download_url"
    fi

    if [[ $? -ne 0 ]]; then
        echo -e "${RED}Caddy download failed.${PLAIN}"
        rm -rf /tmp/caddy
        return 1
    fi

    if ! tar -xzf /tmp/caddy/caddy.tar.gz -C /tmp/caddy || [[ ! -f /tmp/caddy/caddy ]]; then
        echo -e "${RED}Failed to extract Caddy binary.${PLAIN}"
        rm -rf /tmp/caddy
        return 1
    fi

    mkdir -p "$XRAY_BIN_DIR" "$CADDY_ETC_DIR" "$CADDY_DATA_DIR" "$CADDY_LOG_DIR"
    mv /tmp/caddy/caddy "$CADDY_BIN_PATH"
    chmod +x "$CADDY_BIN_PATH"
    rm -rf /tmp/caddy
    echo -e "${GREEN}Caddy installed at ${CADDY_BIN_PATH}${PLAIN}"
}

generate_caddyfile() {
    if [[ ! -f "$XRAY_CONFIG_FILE" ]]; then
        echo -e "${RED}Xray config not found!${PLAIN}"
        return 1
    fi

    mkdir -p "$CADDY_ETC_DIR" "$CADDY_DATA_DIR" "$CADDY_LOG_DIR"

    if [[ ! -s "$DOMAINS_FILE" ]]; then
        : > "$CADDY_CONFIG_FILE"
        return 0
    fi

    local ws_port ws_path acme_email=""
    ws_port=$(jq -r '.inbounds[1].port' "$XRAY_CONFIG_FILE")
    ws_path=$(jq -r '.inbounds[1].streamSettings.wsSettings.path' "$XRAY_CONFIG_FILE")
    if [[ -f "$CADDY_EMAIL_FILE" ]]; then
        acme_email=$(tr -d '[:space:]' < "$CADDY_EMAIL_FILE")
    fi

    {
        echo "{"
        echo "    log default {"
        echo "        output file ${CADDY_LOG_DIR}/caddy.log {"
        echo "            roll_size 10mb"
        echo "            roll_keep 3"
        echo "        }"
        echo "        level INFO"
        echo "    }"
        if [[ -n "$acme_email" ]]; then
            echo "    email ${acme_email}"
        fi
        echo "}"
        echo ""

        local domain
        while IFS= read -r domain; do
            [[ -z "$domain" ]] && continue
            cat <<EOF
${domain} {
    @vmess_ws {
        path ${ws_path}
    }
    handle @vmess_ws {
        reverse_proxy 127.0.0.1:${ws_port}
    }
    handle {
        header Content-Type "text/html; charset=utf-8"
        respond "<!DOCTYPE html><html><head><title>Welcome</title></head><body><h1>It works!</h1></body></html>" 200
    }
}

EOF
        done < "$DOMAINS_FILE"
    } > "$CADDY_CONFIG_FILE"
}

validate_caddyfile() {
    XDG_DATA_HOME="$CADDY_DATA_DIR" XDG_CONFIG_HOME="${CADDY_ETC_DIR}/config" \
        "$CADDY_BIN_PATH" validate --config "$CADDY_CONFIG_FILE" --adapter caddyfile >/dev/null 2>&1
}

setup_caddy_service() {
    echo -e "${YELLOW}Setting up Caddy service...${PLAIN}"
    mkdir -p "$CADDY_ETC_DIR/config" "$CADDY_DATA_DIR" "$CADDY_LOG_DIR"

    if $IS_MACOS; then
        mkdir -p "$(dirname "$CADDY_LAUNCHD_FILE")"
        cat > "$CADDY_LAUNCHD_FILE" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key>
    <string>com.xray.caddy.service</string>
    <key>EnvironmentVariables</key>
    <dict>
        <key>XDG_DATA_HOME</key>
        <string>${CADDY_DATA_DIR}</string>
        <key>XDG_CONFIG_HOME</key>
        <string>${CADDY_ETC_DIR}/config</string>
    </dict>
    <key>ProgramArguments</key>
    <array>
        <string>${CADDY_BIN_PATH}</string>
        <string>run</string>
        <string>--environ</string>
        <string>--config</string>
        <string>${CADDY_CONFIG_FILE}</string>
        <string>--adapter</string>
        <string>caddyfile</string>
    </array>
    <key>RunAtLoad</key>
    <true/>
    <key>KeepAlive</key>
    <true/>
    <key>StandardOutPath</key>
    <string>${CADDY_LOG_DIR}/caddy_launchd.log</string>
    <key>StandardErrorPath</key>
    <string>${CADDY_LOG_DIR}/caddy_launchd.err</string>
</dict>
</plist>
EOF
        launchctl unload -w "$CADDY_LAUNCHD_FILE" >/dev/null 2>&1 || true
        launchctl load -w "$CADDY_LAUNCHD_FILE"
    elif $IS_ROOT && [[ -f /etc/openwrt_release ]]; then
        cat > "/etc/init.d/xray-caddy" <<EOF
#!/bin/sh /etc/rc.common
START=99
STOP=10
USE_PROCD=1

PROG=${CADDY_BIN_PATH}
CONF=${CADDY_CONFIG_FILE}

start_service() {
	procd_open_instance
	procd_set_param env XDG_DATA_HOME="${CADDY_DATA_DIR}" XDG_CONFIG_HOME="${CADDY_ETC_DIR}/config"
	procd_set_param command "\$PROG" run --environ --config "\$CONF" --adapter caddyfile
	procd_set_param respawn
	procd_set_param stdout 1
	procd_set_param stderr 1
	procd_set_param user root
	procd_close_instance
}
EOF
        chmod +x /etc/init.d/xray-caddy
        /etc/init.d/xray-caddy enable
        /etc/init.d/xray-caddy restart
    elif $IS_ROOT && [[ -f /etc/alpine-release ]]; then
        cat > "/etc/init.d/xray-caddy" <<EOF
#!/sbin/openrc-run

name="xray-caddy"
description="Caddy Reverse Proxy for Xray"
command="${CADDY_BIN_PATH}"
command_args="run --environ --config ${CADDY_CONFIG_FILE} --adapter caddyfile"
command_background=true
pidfile="/run/xray-caddy.pid"

export XDG_DATA_HOME="${CADDY_DATA_DIR}"
export XDG_CONFIG_HOME="${CADDY_ETC_DIR}/config"

depend() {
    need net
    use dns
}
EOF
        chmod +x /etc/init.d/xray-caddy
        rc-update add xray-caddy default
        service xray-caddy restart
    elif [[ -f /etc/openwrt_release ]] || [[ -f /etc/alpine-release ]]; then
        echo -e "${RED}Error: Non-root Caddy service setup is not supported on OpenWrt/Alpine.${PLAIN}"
        return 1
    else
        if ! $IS_ROOT; then
            mkdir -p "$(dirname "$CADDY_SYSTEMD_FILE")"
        fi

        cat > "$CADDY_SYSTEMD_FILE" <<EOF
[Unit]
Description=Caddy Reverse Proxy for Xray
Documentation=https://caddyserver.com/docs/
After=network.target network-online.target xray.service
Wants=network-online.target

[Service]
$( $IS_ROOT && echo "User=root" )
Environment=XDG_DATA_HOME=${CADDY_DATA_DIR}
Environment=XDG_CONFIG_HOME=${CADDY_ETC_DIR}/config
$( $IS_ROOT && echo "CapabilityBoundingSet=CAP_NET_ADMIN CAP_NET_BIND_SERVICE" )
$( $IS_ROOT && echo "AmbientCapabilities=CAP_NET_ADMIN CAP_NET_BIND_SERVICE" )
NoNewPrivileges=true
ExecStart=${CADDY_BIN_PATH} run --environ --config ${CADDY_CONFIG_FILE} --adapter caddyfile
ExecReload=${CADDY_BIN_PATH} reload --config ${CADDY_CONFIG_FILE} --adapter caddyfile --force
TimeoutStopSec=5s
LimitNOFILE=1048576
Restart=on-failure

[Install]
$( $IS_ROOT && echo "WantedBy=multi-user.target" || echo "WantedBy=default.target" )
EOF

        $SYSTEMCTL_CMD daemon-reload
        $SYSTEMCTL_CMD enable "$CADDY_SERVICE_NAME"
        $SYSTEMCTL_CMD restart "$CADDY_SERVICE_NAME"
    fi
}

reload_or_start_caddy() {
    if $IS_MACOS; then
        if [[ ! -f "$CADDY_LAUNCHD_FILE" ]] || ! is_caddy_running; then
            setup_caddy_service
        else
            XDG_DATA_HOME="$CADDY_DATA_DIR" XDG_CONFIG_HOME="${CADDY_ETC_DIR}/config" \
                "$CADDY_BIN_PATH" reload --config "$CADDY_CONFIG_FILE" --adapter caddyfile --force >/dev/null 2>&1 \
                || setup_caddy_service
        fi
    elif $IS_ROOT && ([[ -f /etc/openwrt_release ]] || [[ -f /etc/alpine-release ]]); then
        if [[ ! -f /etc/init.d/xray-caddy ]] || ! is_caddy_running; then
            setup_caddy_service
        else
            XDG_DATA_HOME="$CADDY_DATA_DIR" XDG_CONFIG_HOME="${CADDY_ETC_DIR}/config" \
                "$CADDY_BIN_PATH" reload --config "$CADDY_CONFIG_FILE" --adapter caddyfile --force >/dev/null 2>&1 \
                || /etc/init.d/xray-caddy restart
        fi
    else
        if [[ ! -f "$CADDY_SYSTEMD_FILE" ]] || ! is_caddy_running; then
            setup_caddy_service
        else
            $SYSTEMCTL_CMD reload "$CADDY_SERVICE_NAME" >/dev/null 2>&1 || $SYSTEMCTL_CMD restart "$CADDY_SERVICE_NAME"
        fi
    fi
}

stop_caddy_service() {
    if $IS_MACOS; then
        [[ -f "$CADDY_LAUNCHD_FILE" ]] && launchctl unload -w "$CADDY_LAUNCHD_FILE" >/dev/null 2>&1 || true
    elif $IS_ROOT && ([[ -f /etc/openwrt_release ]] || [[ -f /etc/alpine-release ]]); then
        [[ -f /etc/init.d/xray-caddy ]] && /etc/init.d/xray-caddy stop >/dev/null 2>&1 || true
    elif [[ -n "${CADDY_SYSTEMD_FILE:-}" && -f "$CADDY_SYSTEMD_FILE" ]]; then
        $SYSTEMCTL_CMD stop "$CADDY_SERVICE_NAME" >/dev/null 2>&1 || true
    fi
}

check_port_conflict_for_caddy() {
    local p info
    for p in 80 443; do
        if port_in_use "$p"; then
            if ! is_caddy_running; then
                echo -e "${RED}Error: Port ${p} is already in use by another process:${PLAIN}"
                if command -v ss >/dev/null 2>&1; then
                    ss -tulnp 2>/dev/null | grep ":${p} " || true
                elif command -v netstat >/dev/null 2>&1; then
                    netstat -tulnp 2>/dev/null | grep ":${p} " || true
                fi
                echo -e "${YELLOW}Please stop the service using port ${p} (e.g., nginx/apache) before enabling Caddy.${PLAIN}"
                return 1
            else
                if command -v ss >/dev/null 2>&1; then
                    info=$(ss -tulnp 2>/dev/null | grep ":${p} " || true)
                    if [[ -n "$info" ]] && ! echo "$info" | grep -qi "caddy"; then
                        echo -e "${RED}Error: Port ${p} is occupied by a non-Caddy process:${PLAIN}"
                        echo "$info"
                        return 1
                    fi
                fi
            fi
        fi
    done
    return 0
}

normalize_domain() {
    local d="$1"
    d=$(echo "$d" | tr -d '[:space:]' | tr '[:upper:]' '[:lower:]')
    d="${d#http://}"
    d="${d#https://}"
    d="${d%%/*}"
    d="${d%%:*}"
    echo "$d"
}

domain_invalid() {
    local d="$1"
    ! [[ "$d" =~ ^([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z]{2,}$ ]]
}

check_domain_dns() {
    local domain="$1"
    local server_ipv4 server_ipv6 resolved_ips=""

    server_ipv4=$(curl -s4 -m 4 ifconfig.me 2>/dev/null || curl -s4 -m 4 api.ip.sb/ip 2>/dev/null || true)
    server_ipv6=$(curl -s6 -m 4 ifconfig.me 2>/dev/null || true)

    if command -v getent >/dev/null 2>&1; then
        resolved_ips=$(getent ahosts "$domain" 2>/dev/null | awk '{print $1}' | sort -u | tr '\n' ' ')
    elif command -v dig >/dev/null 2>&1; then
        resolved_ips=$(dig +short "$domain" A "$domain" AAAA 2>/dev/null | sort -u | tr '\n' ' ')
    elif command -v nslookup >/dev/null 2>&1; then
        resolved_ips=$(nslookup "$domain" 2>/dev/null | awk '/^Address: / {print $2}' | sort -u | tr '\n' ' ')
    fi

    if [[ -z "$resolved_ips" ]]; then
        echo -e "${YELLOW}Warning: Could not resolve DNS records for ${domain}.${PLAIN}"
        read -p "Certificate issuance requires DNS pointing to this server. Continue anyway? [y/N]: " ans
        [[ "$ans" =~ ^[Yy]$ ]]
        return $?
    fi

    local matched=false
    if [[ -n "$server_ipv4" ]] && echo " $resolved_ips " | grep -Fq " $server_ipv4 "; then
        matched=true
    fi
    if [[ -n "$server_ipv6" ]] && echo " $resolved_ips " | grep -Fq " $server_ipv6 "; then
        matched=true
    fi

    if ! $matched; then
        echo -e "${YELLOW}Warning: ${domain} resolves to [${resolved_ips% }], which does not match this server IP (${server_ipv4:-unknown}${server_ipv6:+, $server_ipv6}).${PLAIN}"
        echo -e "${YELLOW}If you use Cloudflare proxy (orange cloud), set SSL/TLS mode to 'Full' or use DNS-only during first cert issuance.${PLAIN}"
        read -p "Continue anyway? [y/N]: " ans
        [[ "$ans" =~ ^[Yy]$ ]]
        return $?
    fi
    return 0
}

find_domain_cert_file() {
    local domain="$1"
    if [[ -d "${CADDY_DATA_DIR}/caddy/certificates" ]]; then
        find "${CADDY_DATA_DIR}/caddy/certificates" -type f -name "${domain}.crt" 2>/dev/null | head -n 1
    fi
}

verify_domain_cert() {
    local domain="$1"
    local cert_file="" attempt=0 max_attempts=15

    echo -e "${YELLOW}Waiting for Caddy to obtain TLS certificate for ${domain} (up to 30s)...${PLAIN}"
    while (( attempt < max_attempts )); do
        cert_file=$(find_domain_cert_file "$domain")
        if [[ -n "$cert_file" && -s "$cert_file" ]]; then
            echo -e "${GREEN}TLS certificate obtained for ${domain}!${PLAIN}"
            if command -v openssl >/dev/null 2>&1; then
                openssl x509 -in "$cert_file" -noout -subject -issuer -dates 2>/dev/null || true
            fi
            return 0
        fi
        sleep 2
        attempt=$((attempt + 1))
    done

    # Fallback: test live TLS handshake on localhost:443 with SNI
    if command -v openssl >/dev/null 2>&1; then
        if echo | openssl s_client -servername "$domain" -connect 127.0.0.1:443 2>/dev/null | grep -q "BEGIN CERTIFICATE"; then
            echo -e "${GREEN}TLS endpoint is active for ${domain}!${PLAIN}"
            return 0
        fi
    fi

    echo -e "${YELLOW}Certificate for ${domain} has not finished issuing yet.${PLAIN}"
    echo -e "${YELLOW}Caddy will keep retrying automatically in the background. Please ensure:${PLAIN}"
    echo -e "  1. Domain DNS A/AAAA record points to this server IP."
    echo -e "  2. Cloud firewall / security group allows TCP 80 and TCP 443."
    if [[ -f "${CADDY_LOG_DIR}/caddy.log" ]]; then
        echo -e "${YELLOW}Recent Caddy logs:${PLAIN}"
        tail -n 15 "${CADDY_LOG_DIR}/caddy.log"
    elif [[ -n "${CADDY_SYSTEMD_FILE:-}" && -f "$CADDY_SYSTEMD_FILE" ]]; then
        journalctl -u "$CADDY_SERVICE_NAME" --no-pager -n 15 2>/dev/null || true
    fi
    return 1
}

add_domain() {
    local preset_domain="${1:-}"
    if [[ ! -f "$XRAY_CONFIG_FILE" ]]; then
        echo -e "${RED}Xray is not installed. Please install Xray first.${PLAIN}"
        return 1
    fi

    install_caddy || return 1
    check_port_conflict_for_caddy || return 1

    if ! $IS_ROOT && ! $IS_MACOS; then
        echo -e "${YELLOW}Note: Non-root Linux requires CAP_NET_BIND_SERVICE on ${CADDY_BIN_PATH} to bind ports 80 and 443.${PLAIN}"
    fi

    local domain
    if [[ -n "$preset_domain" ]]; then
        domain=$(normalize_domain "$preset_domain")
    else
        read -p "Enter domain name for Caddy TLS reverse proxy (e.g. proxy.example.com): " domain
        domain=$(normalize_domain "$domain")
    fi

    if [[ -z "$domain" ]] || domain_invalid "$domain"; then
        echo -e "${RED}Invalid domain name: '${domain}'${PLAIN}"
        return 1
    fi

    mkdir -p "$CADDY_ETC_DIR"
    touch "$DOMAINS_FILE"

    if grep -Fxq "$domain" "$DOMAINS_FILE"; then
        echo -e "${YELLOW}Domain '${domain}' is already configured.${PLAIN}"
        return 0
    fi

    check_domain_dns "$domain" || {
        echo -e "${YELLOW}Cancelled adding domain '${domain}'.${PLAIN}"
        return 1
    }

    if [[ ! -f "$CADDY_EMAIL_FILE" ]]; then
        local email_input
        read -p "Enter email for ACME certificate notifications (optional, press Enter to skip): " email_input
        email_input=$(echo "$email_input" | tr -d '[:space:]')
        if [[ -n "$email_input" ]]; then
            echo "$email_input" > "$CADDY_EMAIL_FILE"
        else
            : > "$CADDY_EMAIL_FILE"
        fi
    fi

    open_port 80
    open_port 443

    local domains_backup caddyfile_backup
    domains_backup=$(mktemp)
    caddyfile_backup=$(mktemp)
    cp "$DOMAINS_FILE" "$domains_backup"
    [[ -f "$CADDY_CONFIG_FILE" ]] && cp "$CADDY_CONFIG_FILE" "$caddyfile_backup"

    echo "$domain" >> "$DOMAINS_FILE"
    generate_caddyfile

    if ! validate_caddyfile; then
        echo -e "${RED}Generated Caddyfile failed validation! Rolling back changes.${PLAIN}"
        mv "$domains_backup" "$DOMAINS_FILE"
        if [[ -s "$caddyfile_backup" ]]; then
            mv "$caddyfile_backup" "$CADDY_CONFIG_FILE"
        else
            rm -f "$caddyfile_backup" "$CADDY_CONFIG_FILE"
        fi
        return 1
    fi
    rm -f "$domains_backup" "$caddyfile_backup"

    reload_or_start_caddy

    if ! is_caddy_running; then
        echo -e "${RED}Caddy failed to start! Check logs:${PLAIN}"
        if [[ -n "${CADDY_SYSTEMD_FILE:-}" && -f "$CADDY_SYSTEMD_FILE" ]]; then
            journalctl -u "$CADDY_SERVICE_NAME" --no-pager -n 15 2>/dev/null || true
        elif [[ -f "${CADDY_LOG_DIR}/caddy.log" ]]; then
            tail -n 15 "${CADDY_LOG_DIR}/caddy.log"
        fi
        return 1
    fi

    verify_domain_cert "$domain" || true
    show_info
}

remove_domain() {
    if [[ ! -s "$DOMAINS_FILE" ]]; then
        echo -e "${YELLOW}No domains are currently configured.${PLAIN}"
        return
    fi

    echo -e "${YELLOW}Configured domains:${PLAIN}"
    local i=1 domains=() line
    while IFS= read -r line; do
        [[ -z "$line" ]] && continue
        domains+=("$line")
        echo -e "  ${i}. ${line}"
        ((i++))
    done < "$DOMAINS_FILE"

    read -p "Enter domain number to remove (or 'all' to remove all, Enter to cancel): " sel
    [[ -z "$sel" ]] && return

    if [[ "$sel" == "all" ]]; then
        : > "$DOMAINS_FILE"
    elif [[ "$sel" =~ ^[0-9]+$ ]] && (( sel >= 1 && sel <= ${#domains[@]} )); then
        local target="${domains[$((sel-1))]}"
        local tmp_file
        tmp_file=$(mktemp)
        grep -Fvx -- "$target" "$DOMAINS_FILE" > "$tmp_file" || true
        mv "$tmp_file" "$DOMAINS_FILE"
        echo -e "${GREEN}Removed domain: ${target}${PLAIN}"
    else
        echo -e "${RED}Invalid selection.${PLAIN}"
        return
    fi

    if [[ -s "$DOMAINS_FILE" ]]; then
        generate_caddyfile
        if validate_caddyfile; then
            reload_or_start_caddy
        else
            echo -e "${RED}Caddyfile validation failed after removal.${PLAIN}"
        fi
    else
        rm -f "$CADDY_CONFIG_FILE"
        stop_caddy_service
        echo -e "${YELLOW}No domains remaining. Caddy service stopped.${PLAIN}"
    fi

    show_info
}

check_domains_status() {
    echo -e "--------------------------------"
    if is_caddy_installed; then
        echo -e "Caddy Binary: ${GREEN}${CADDY_BIN_PATH}${PLAIN}"
    else
        echo -e "Caddy Binary: ${YELLOW}Not installed${PLAIN}"
    fi
    if is_caddy_running; then
        echo -e "Caddy Status: ${GREEN}Running${PLAIN}"
    else
        echo -e "Caddy Status: ${RED}Stopped${PLAIN}"
    fi

    if [[ ! -s "$DOMAINS_FILE" ]]; then
        echo -e "Domains:      ${YELLOW}None${PLAIN}"
        echo -e "--------------------------------"
        return
    fi

    echo -e "Configured Domains & Certificates:"
    local domain cert_file
    while IFS= read -r domain; do
        [[ -z "$domain" ]] && continue
        cert_file=$(find_domain_cert_file "$domain")
        echo -e "  - ${GREEN}${domain}${PLAIN}"
        if [[ -n "$cert_file" && -s "$cert_file" ]]; then
            echo -e "    Cert File: ${cert_file}"
            if command -v openssl >/dev/null 2>&1; then
                openssl x509 -in "$cert_file" -noout -issuer -dates 2>/dev/null | sed 's/^/    /'
            fi
        else
            echo -e "    Cert Status: ${YELLOW}Pending / Not found locally${PLAIN}"
        fi
    done < "$DOMAINS_FILE"
    echo -e "--------------------------------"
}

install_full() {
    install_dependencies
    install_xray_core
    generate_config
    open_port $VMESS_PORT
    open_port $VMESS_WS_PORT
    setup_service
    install_caddy || echo -e "${YELLOW}Warning: Caddy installation failed. You can retry later via menu option 5.${PLAIN}"
    create_shortcut

    if is_running; then
        local init_domain=""
        read -p "Configure a domain for Caddy TLS reverse proxy now? (Enter domain or press Enter to skip): " init_domain
        if [[ -n "$init_domain" ]]; then
            add_domain "$init_domain"
        else
            show_info
            echo -e "${YELLOW}Tip: Run 'xr' and choose option 5 anytime to add a domain with automatic HTTPS certificate.${PLAIN}"
        fi
    else
        echo -e "${RED}Xray failed to start! Please check logs.${PLAIN}"
        if [[ -f /etc/systemd/system/xray.service ]]; then
            journalctl -u xray --no-pager | tail -n 10
        fi
    fi
}

uninstall_xray() {
    echo -e "${YELLOW}Uninstalling Xray and Caddy...${PLAIN}"
    if [[ -f "$XRAY_CONFIG_FILE" ]]; then
        PORTS=$(jq -r '.inbounds[].port' "$XRAY_CONFIG_FILE")
        for port in $PORTS; do
            close_port $port
        done
    fi

    if [[ -f "$CADDY_CONFIG_FILE" ]] || [[ -s "$DOMAINS_FILE" ]]; then
        close_port 80
        close_port 443
    fi

    stop_caddy_service
    if $IS_MACOS; then
        launchctl unload -w "$LAUNCHD_FILE" >/dev/null 2>&1 || true
        rm -f "$LAUNCHD_FILE" "$CADDY_LAUNCHD_FILE"
    elif $IS_ROOT && ([[ -f /etc/openwrt_release ]] || [[ -f /etc/alpine-release ]]); then
        /etc/init.d/xray stop >/dev/null 2>&1 || true
        if command -v rc-update >/dev/null; then
            rc-update del xray default >/dev/null 2>&1 || true
            rc-update del xray-caddy default >/dev/null 2>&1 || true
        else
            /etc/init.d/xray disable >/dev/null 2>&1 || true
            /etc/init.d/xray-caddy disable >/dev/null 2>&1 || true
        fi
        rm -f /etc/init.d/xray /etc/init.d/xray-caddy
    else
        $SYSTEMCTL_CMD stop xray >/dev/null 2>&1 || true
        $SYSTEMCTL_CMD disable xray >/dev/null 2>&1 || true
        [[ -n "${CADDY_SERVICE_NAME:-}" ]] && $SYSTEMCTL_CMD disable "$CADDY_SERVICE_NAME" >/dev/null 2>&1 || true
        rm -f "$SYSTEMD_FILE" "${CADDY_SYSTEMD_FILE:-}"
        $SYSTEMCTL_CMD daemon-reload
    fi

    rm -f "$XRAY_BIN_PATH" "$CADDY_BIN_PATH"
    rm -rf "$XRAY_ETC_DIR" "$CADDY_DATA_DIR"
    rm -rf "$XRAY_LOG_DIR"
    rm -f "$XRAY_SHORTCUT_PATH"

    echo -e "${GREEN}Xray and Caddy uninstalled.${PLAIN}"
}

port_in_use() {
    local port=$1
    if command -v netstat >/dev/null; then
        netstat -tuln | grep -q ":$port "
    elif command -v ss >/dev/null; then
        ss -tuln | grep -q ":$port "
    else
        return 1
    fi
}

port_invalid() {
    local port=$1
    ! [[ "$port" =~ ^[0-9]+$ ]] || (( port < 1 || port > 65535 ))
}

random_free_port() {
    local p
    while true; do
        p=$((RANDOM % 15536 + 50000))
        if port_in_use "$p"; then continue; fi
        echo "$p"
        break
    done
}

change_port() {
    if [[ ! -f "$XRAY_CONFIG_FILE" ]]; then
        echo -e "${RED}Xray not installed.${PLAIN}"
        return
    fi
    
    OLD_VMESS_PORT=$(jq -r '.inbounds[0].port' "$XRAY_CONFIG_FILE")
    OLD_VMESS_WS_PORT=$(jq -r '.inbounds[1].port' "$XRAY_CONFIG_FILE")
    
    echo -e "Current VMess TCP Port: ${GREEN}${OLD_VMESS_PORT}${PLAIN}"
    echo -e "Current VMess WS Port: ${GREEN}${OLD_VMESS_WS_PORT}${PLAIN}"
    
    read -p "Enter new VMess TCP Port (default random): " NEW_VMESS_PORT
    if [[ -z "$NEW_VMESS_PORT" ]]; then
        NEW_VMESS_PORT=$(random_free_port)
    else
        while port_invalid "$NEW_VMESS_PORT" || port_in_use "$NEW_VMESS_PORT"; do
            if port_invalid "$NEW_VMESS_PORT"; then
                echo -e "${RED}Invalid port: '${NEW_VMESS_PORT}' (must be a number 1-65535)${PLAIN}"
            else
                echo -e "${RED}Port ${NEW_VMESS_PORT} is already in use.${PLAIN}"
            fi
            read -p "Enter new VMess TCP Port (default random): " NEW_VMESS_PORT
            if [[ -z "$NEW_VMESS_PORT" ]]; then
                NEW_VMESS_PORT=$(random_free_port)
                break
            fi
        done
    fi
    echo -e "Using VMess TCP Port: ${GREEN}${NEW_VMESS_PORT}${PLAIN}"
    
    read -p "Enter new VMess WS Port (default random): " NEW_VMESS_WS_PORT
    if [[ -z "$NEW_VMESS_WS_PORT" ]]; then
        while true; do
            NEW_VMESS_WS_PORT=$(random_free_port)
            if [[ "$NEW_VMESS_WS_PORT" -eq "$NEW_VMESS_PORT" ]]; then continue; fi
            break
        done
    else
        while port_invalid "$NEW_VMESS_WS_PORT" || port_in_use "$NEW_VMESS_WS_PORT" || [[ "$NEW_VMESS_WS_PORT" -eq "$NEW_VMESS_PORT" ]]; do
            if port_invalid "$NEW_VMESS_WS_PORT"; then
                echo -e "${RED}Invalid port: '${NEW_VMESS_WS_PORT}' (must be a number 1-65535)${PLAIN}"
            elif [[ "$NEW_VMESS_WS_PORT" -eq "$NEW_VMESS_PORT" ]]; then
                echo -e "${RED}VMess WS Port cannot be the same as VMess TCP Port.${PLAIN}"
            else
                echo -e "${RED}Port ${NEW_VMESS_WS_PORT} is already in use.${PLAIN}"
            fi
            read -p "Enter new VMess WS Port (default random): " NEW_VMESS_WS_PORT
            if [[ -z "$NEW_VMESS_WS_PORT" ]]; then
                while true; do
                    NEW_VMESS_WS_PORT=$(random_free_port)
                    if [[ "$NEW_VMESS_WS_PORT" -eq "$NEW_VMESS_PORT" ]]; then continue; fi
                    break
                done
                break
            fi
        done
    fi
    echo -e "Using VMess WS Port: ${GREEN}${NEW_VMESS_WS_PORT}${PLAIN}"
    
    TMP_FILE=$(mktemp)
    jq --arg vmess_port "$NEW_VMESS_PORT" --arg vmess_ws_port "$NEW_VMESS_WS_PORT" \
       '.inbounds[0].port = ($vmess_port|tonumber) | .inbounds[1].port = ($vmess_ws_port|tonumber)' \
       "$XRAY_CONFIG_FILE" > "$TMP_FILE" && mv "$TMP_FILE" "$XRAY_CONFIG_FILE"
    
    close_port $OLD_VMESS_PORT
    close_port $OLD_VMESS_WS_PORT
    open_port $NEW_VMESS_PORT
    open_port $NEW_VMESS_WS_PORT
    
    restart_service
    if [[ -s "$DOMAINS_FILE" ]] && is_caddy_installed; then
        generate_caddyfile
        if validate_caddyfile; then
            reload_or_start_caddy
        else
            echo -e "${YELLOW}Warning: Caddyfile validation failed after port change.${PLAIN}"
        fi
    fi
    show_info
}

toggle_bbr() {
    if $IS_MACOS; then
        echo -e "${YELLOW}BBR toggle is only supported on Linux.${PLAIN}"
        return
    fi
    if ! $IS_ROOT; then
        echo -e "${RED}Error: Modifying BBR requires root privileges.${PLAIN}"
        return
    fi
    if [[ -f /etc/sysctl.conf ]]; then
        if grep -q "net.ipv4.tcp_congestion_control=bbr" /etc/sysctl.conf; then
            echo -e "${YELLOW}Disabling BBR...${PLAIN}"
            sed -i '/net.core.default_qdisc=fq/d' /etc/sysctl.conf
            sed -i '/net.ipv4.tcp_congestion_control=bbr/d' /etc/sysctl.conf
            sysctl -p
            echo -e "${GREEN}BBR disabled.${PLAIN}"
        else
            echo -e "${YELLOW}Enabling BBR...${PLAIN}"
            echo "net.core.default_qdisc=fq" >> /etc/sysctl.conf
            echo "net.ipv4.tcp_congestion_control=bbr" >> /etc/sysctl.conf
            sysctl -p
            echo -e "${GREEN}BBR enabled.${PLAIN}"
        fi
    fi
}

menu() {
    clear 2>/dev/null || true
    echo -e "Xray VMess + Caddy Management Script"
    echo -e "--------------------------------"
    if is_running; then
        echo -e "Xray Status:  ${GREEN}Running${PLAIN}"
    else
        echo -e "Xray Status:  ${RED}Stopped${PLAIN}"
    fi
    if is_caddy_running; then
        echo -e "Caddy Status: ${GREEN}Running${PLAIN}"
    elif is_caddy_installed; then
        echo -e "Caddy Status: ${YELLOW}Stopped${PLAIN}"
    else
        echo -e "Caddy Status: ${YELLOW}Not Installed${PLAIN}"
    fi
    if [[ -s "$DOMAINS_FILE" ]]; then
        echo -e "Domains:      ${GREEN}$(tr '\n' ',' < "$DOMAINS_FILE" | sed 's/,$//; s/,/, /g')${PLAIN}"
    else
        echo -e "Domains:      ${YELLOW}None${PLAIN}"
    fi
    echo -e "--------------------------------"
    echo -e "1. Install Xray (with Caddy)"
    echo -e "2. Uninstall Xray (and Caddy)"
    echo -e "3. Change Port"
    echo -e "4. Show Info"
    echo -e "5. Add Domain (Caddy Auto TLS)"
    echo -e "6. Remove Domain"
    echo -e "7. Domain & Certificate Status"
    if ! $IS_MACOS && grep -q "net.ipv4.tcp_congestion_control=bbr" /etc/sysctl.conf 2>/dev/null; then
        echo -e "8. Disable BBR"
    else
        echo -e "8. Enable BBR"
    fi
    echo -e "0. Exit"
    echo -e "--------------------------------"
    read -p "Choose an option: " choice

    case $choice in
        1) install_full ;;
        2) uninstall_xray ;;
        3) change_port ;;
        4) show_info ;;
        5) add_domain ;;
        6) remove_domain ;;
        7) check_domains_status ;;
        8) toggle_bbr ;;
        0) exit 0 ;;
        *) echo -e "${RED}Invalid option${PLAIN}" ;;
    esac
}

main() {
    check_root
    menu
}

main
