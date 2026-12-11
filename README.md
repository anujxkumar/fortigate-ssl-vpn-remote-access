# FortiGate SSL VPN for remote users

> **Use this when:** a branch FortiGate needs tunnel-mode remote access for a small group of users.
> **Platforms:** FortiOS 7.0–7.4 (see note on 7.6)  ·  **Effort:** 1–2 h  ·  **Risk:** Medium (internet-facing service)

> [!NOTE]
> **In plain words:** This gives a small group of people secure access to the office network from anywhere, through the office FortiGate firewall. The guide covers who is allowed in, what they can reach, timeouts, and blocking connections from countries you don't expect.
>
> **Who it helps:** Small offices with a FortiGate that need remote access.  
> **What you end up with:** A working, locked-down remote-access VPN.  
> **Real-world size:** 1–2 hours. The VPN faces the internet, so the security steps matter. Read the note on FortiOS 7.6 first.

**At a glance**

```mermaid
flowchart LR
  U["Remote user<br/>FortiClient"] -- "SSL VPN tunnel<br/>+ MFA" --> FG["Branch FortiGate"]
  G["User group<br/>LDAP or SAML"] -.-> FG
  FG -- "firewall policy" --> LAN["Internal resources"]
```

> ⚠️ **FortiOS 7.6.3 and later** no longer support SSL VPN tunnel mode on any model (web mode continues as *Agentless VPN*), and 7.6.0+ already dropped SSL VPN on some smaller models. Tunnel-mode configuration isn't carried over on upgrade, so migrate to **IPsec dial-up (FortiClient IKEv2)** before upgrading. Use Option B below for new builds.

## Contents
- [Repository contents](#repository-contents)
- [1. Overview & scope](#1-overview--scope)
- [2. Review / discovery](#2-review--discovery)
- [3. Planning](#3-planning)
- [4. Deployment / configuration](#4-deployment--configuration)
- [5. Validation & testing](#5-validation--testing)
- [6. Rollback](#6-rollback)
- [7. Findings & exceptions](#7-findings--exceptions)
- [8. Lessons learned](#8-lessons-learned)
- [References](#references)

## Repository contents
| Path | What it is |
|---|---|
| [`configs/ssl-vpn.conf`](configs/ssl-vpn.conf) | Hardened SSL VPN (tunnel mode) template for FortiOS 7.0–7.4 |
| [`configs/ipsec-ikev2-dialup.conf`](configs/ipsec-ikev2-dialup.conf) | IPsec IKEv2 dial-up for FortiClient: the replacement for SSL VPN tunnel mode on 7.6+ |
| [`docs/gui-step-by-step.md`](docs/gui-step-by-step.md) | Click-by-click SSL VPN build, incl. SAML with Entra ID for MFA |
| [`docs/migrate-to-ipsec-dialup.md`](docs/migrate-to-ipsec-dialup.md) | Planning and cutover from SSL VPN to IPsec dial-up |
| [`scripts/sslvpn-audit.txt`](scripts/sslvpn-audit.txt) | CLI bundle to audit an existing SSL VPN (timeouts, DNS, MFA, cert, rules) |
| [`scripts/Test-FortiVpnClient.ps1`](scripts/Test-FortiVpnClient.ps1) | Client-side checks after connecting: IP, routes, DNS, reachability |

---

## 1. Overview & scope
Local or LDAP users in a group, a tunnel IP pool, a tunnel-access portal, firewall policies to the LAN, sensible timeouts, DNS for clients, and a geo restriction.

---

## 2. Review / discovery
```
show full-configuration vpn ssl settings
show vpn ssl web portal
show user group
get vpn ssl monitor            # who is connected right now
```
Questions:
1. How many users? Local accounts or LDAP/SAML?
2. Which internal resources do they need? (Restrict policies to those.)
3. Do they need internal **name** resolution (file shares by name)?
4. Is MFA available (FortiToken, SAML IdP)?
5. Which countries will users connect from?

---

## 3. Planning
| Decision | Recommendation |
|---|---|
| Authentication | SAML (Entra ID) or LDAP + MFA. Use local accounts only for very small sites |
| Pool | Dedicated range that doesn't overlap any site, e.g. `10.212.134.200-250` |
| Split tunnel | Enabled, routing only the internal subnets |
| Idle timeout | 1–2 h (`3600`–`7200`). Avoid `0` (never) on an internet-facing VPN |
| Auth timeout | 8 h default (`28800`), so users re-authenticate daily |
| Certificate | Public cert for the VPN FQDN, **not** `Fortinet_Factory` |
| Geo restriction | Allow only the expected countries on the SSL VPN source address |

---

## 4. Deployment / configuration

### Option A – SSL VPN tunnel mode (FortiOS 7.0–7.4)
Build in this order: users and group → tunnel pool address → portal (`tunnel-access`, split tunnel, routing address = internal LANs) → `vpn ssl settings` (cert, pool, source interface, auth rule, DNS, timeouts) → firewall policy `ssl.root` → `internal` scoped to the group, NAT disabled → optional geo restriction. Replace the `<PLACEHOLDERS>` and paste section by section. Full file: [`configs/ssl-vpn.conf`](configs/ssl-vpn.conf). GUI version, including SAML with Entra ID for MFA: [`docs/gui-step-by-step.md`](docs/gui-step-by-step.md).

```
# FortiGate SSL VPN (tunnel mode) - sanitized template, FortiOS 7.0-7.4

config user local
    edit "vpn.user1"
        set type password
        set passwd <SET_STRONG_PASSWORD>
    next
end

config user group
    edit "GRP-SSLVPN-Users"
        set member "vpn.user1"
    next
end

config firewall address
    edit "SSLVPN_POOL"
        set type iprange
        set start-ip 10.212.134.200
        set end-ip 10.212.134.250
    next
    edit "SITE_LAN"
        set subnet 192.168.50.0 255.255.255.0
    next
    edit "GEO-Allowed-US"                # geo restriction
        set type geography
        set country "US"
    next
    edit "GEO-Allowed-IN"
        set type geography
        set country "IN"
    next
end

config firewall addrgrp
    edit "GEO-SSLVPN-Allowed"
        set member "GEO-Allowed-US" "GEO-Allowed-IN"
    next
end

config vpn ssl web portal
    edit "tunnel-access"
        set tunnel-mode enable
        set ip-pools "SSLVPN_POOL"
        set split-tunneling enable
        set split-tunneling-routing-address "SITE_LAN"
    next
end

config vpn ssl settings
    set servercert "<PUBLIC_CERT_NAME>"     # not Fortinet_Factory
    set tunnel-ip-pools "SSLVPN_POOL"
    set source-interface "wan1"
    set source-address "GEO-SSLVPN-Allowed"
    set default-portal "tunnel-access"
    set port 443
    set dns-server1 <INTERNAL_DNS_IP>
    set dns-suffix "contoso.local"
    set idle-timeout 7200                   # 2 h; default 300 s causes "random" drops
    set auth-timeout 28800                  # 8 h hard re-auth
    set login-attempt-limit 3
    set login-block-time 300
    config authentication-rule
        edit 1
            set groups "GRP-SSLVPN-Users"
            set portal "tunnel-access"
        next
    end
end

config firewall policy
    edit 0
        set name "SSLVPN-to-LAN"
        set srcintf "ssl.root"
        set dstintf "internal"
        set srcaddr "SSLVPN_POOL"
        set dstaddr "SITE_LAN"
        set groups "GRP-SSLVPN-Users"
        set action accept
        set schedule "always"
        set service "ALL"                   # tighten to required services where possible
        set nat disable
    next
end
```

### Option B – IPsec IKEv2 dial-up for FortiClient (FortiOS 7.6.3+ or new builds)
The replacement for SSL VPN tunnel mode. Full file: [`configs/ipsec-ikev2-dialup.conf`](configs/ipsec-ikev2-dialup.conf); planning and cutover from an existing SSL VPN: [`docs/migrate-to-ipsec-dialup.md`](docs/migrate-to-ipsec-dialup.md).

```
# FortiGate IPsec IKEv2 dial-up for FortiClient (remote access)
# Use on FortiOS 7.4/7.6+ where SSL VPN tunnel mode is removed or being retired.
# Authentication: IKEv2 EAP against a user group (local/LDAP/RADIUS) or SAML (7.6+, see Fortinet docs).
# Verify each command against the FortiOS reference for your exact version before production.

config firewall address
    edit "RA_POOL"
        set type iprange
        set start-ip 10.212.140.10
        set end-ip 10.212.140.200
    next
    edit "SITE_LAN"
        set subnet 192.168.50.0 255.255.255.0
    next
end

config vpn ipsec phase1-interface
    edit "RA-IKEv2"
        set type dynamic
        set interface "wan1"
        set ike-version 2
        set peertype any
        set net-device disable
        set mode-cfg enable
        set proposal aes256-sha256 aes256gcm-prfsha384
        set dhgrp 14 19 20
        set dpd on-idle
        set eap enable
        set eap-identity send-request
        set authusrgrp "GRP-VPN-Users"
        set assign-ip-from range
        set ipv4-start-ip 10.212.140.10
        set ipv4-end-ip 10.212.140.200
        set dns-mode manual
        set ipv4-dns-server1 <INTERNAL_DNS_IP>
        set ipv4-split-include "SITE_LAN"
        set client-auto-negotiate enable
        set client-keep-alive enable
        set psksecret <PSK_FROM_VAULT>    # or certificate-based server auth (recommended)
    next
end

config vpn ipsec phase2-interface
    edit "RA-IKEv2-p2"
        set phase1name "RA-IKEv2"
        set proposal aes256-sha256 aes256gcm
        set dhgrp 14 19 20
    next
end

config firewall policy
    edit 0
        set name "RA-IKEv2-to-LAN"
        set srcintf "RA-IKEv2"
        set dstintf "internal"
        set srcaddr "RA_POOL"
        set dstaddr "SITE_LAN"
        set groups "GRP-VPN-Users"
        set action accept
        set schedule "always"
        set service "ALL"           # tighten to required services
        set nat disable
    next
end

# Restrict who can even start IKE (local-in policy), e.g. allowed countries only
config firewall local-in-policy
    edit 0
        set intf "wan1"
        set srcaddr "GEO-NOT-ALLOWED"   # address group of type geography (inverse list), create first
        set dstaddr "all"
        set service "IKE"
        set schedule "always"
        set action deny
    next
end
```

### Audit an existing SSL VPN first
Run the read-only CLI bundle in [`scripts/sslvpn-audit.txt`](scripts/sslvpn-audit.txt) (timeouts, DNS, MFA, certificate, rules) before changing anything.

---

## 5. Validation & testing
| Test | Expected |
|---|---|
| FortiClient connects with a test user | Gets an IP from the pool |
| `ping <internal host>` / `\\fileserver` by name | ✅ (name needs `dns-server1`) |
| User **not** in the group | Rejected |
| Connect from a disallowed country (VPN-out test) | Rejected |
| Leave idle past `idle-timeout` | Session drops |
| `get vpn ssl monitor` | Shows the session, user and duration |

On a connected test laptop, run [`Test-FortiVpnClient.ps1`](scripts/Test-FortiVpnClient.ps1) to check the VPN adapter IP, routes, DNS and reachability:
```powershell
.\scripts\Test-FortiVpnClient.ps1 -Targets 10.10.1.10, fileserver.contoso.local
```

---

## 6. Rollback
`config vpn ssl settings` → `set status disable` stops the service immediately without deleting the configuration.

---

## 7. Findings & exceptions
| # | Symptom / finding | Root cause | Fix |
|---|---|---|---|
| F1 | A user kept getting disconnected | Likely cause: `idle-timeout` was the factory default of **300 s (5 min)**, so sessions with no traffic drop | Raise to 1–2 h; explain the trade-off with `auth-timeout` |
| F2 | No DNS pushed to VPN clients (`dns-server1 0.0.0.0`) | Users can't reach internal names such as `\\server\share` | `set dns-server1 <internal-dns>` |
| F3 | `force-two-factor-auth disable` on an internet-facing portal | Default config | Raised as a security finding; MFA recommended |
| F4 | `Fortinet_Factory` certificate in use | Default config | Users get cert warnings; replace with a public cert |
| F5 | "Can I set idle timeout to max?" | Range is `1–259200` s, or `0` = never | Recommend a bounded value (1–2 h); `0` leaves idle sessions open indefinitely |

**Exception:** local accounts were used (a small site with no IdP integration available yet). Recommended follow-up: move to SAML + MFA.

---

## 8. Lessons learned
1. **Know the defaults.** A common cause of "VPN keeps dropping" is `idle-timeout 300`.
2. `idle-timeout` (inactivity) and `auth-timeout` (hard session cap) are separate settings. Explain both to the client.
3. Push internal DNS to clients, or users will report that "the VPN doesn't work" when only name resolution is failing.
4. Check the FortiOS release notes before building new SSL VPN, because tunnel mode is being retired.


---

## Symptoms and error messages this guide helps with

If you searched for one of these, you're in the right place:

- **FortiClient: "Credential or SSLVPN configuration is wrong (-7200)"**: Wrong user group, realm, or authentication settings.
- **FortiClient: "Unable to establish the VPN connection. The VPN server may be unreachable (-14)"**: Port, certificate or TLS settings.
- **FortiClient SSL VPN stuck at 98%**: Client adapter, DNS or routing issues on the PC.
- **FortiGate SSL VPN tunnel mode removed in newer FortiOS**: Plan a move to IPsec dial-up or ZTNA.

## References
**Fortinet**
- [SSL VPN (FortiOS 7.4 administration guide)](https://docs.fortinet.com/document/fortigate/7.4.3/administration-guide/371626)
- [SSL VPN best practices](https://docs.fortinet.com/document/fortigate/7.4.5/administration-guide/869159)
- [SSL VPN tunnel mode to IPsec VPN migration (FortiOS 7.6)](https://docs.fortinet.com/document/fortigate/7.6.5/administration-guide/155142)
- [SSL VPN to dial-up VPN migration](https://docs.fortinet.com/document/fortigate/7.6.6/administration-guide/140089)
