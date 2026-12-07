# FortiGate SSL VPN for remote users

> **Use this when:** a branch FortiGate needs tunnel-mode remote access for a small group of users.
> **Platforms:** FortiOS 7.0–7.4 (see note on 7.6)  ·  **Effort:** 1–2 h  ·  **Risk:** Medium (internet-facing service)

> ⚠️ **FortiOS 7.6+** removes SSL VPN tunnel mode on many models in favour of **IPsec dial-up / FortiClient IKEv2**. Check your model and version before building new SSL VPN. Plan new builds on IPsec remote access where possible.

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

See [`configs/ssl-vpn.conf`](configs/ssl-vpn.conf) for the full template. In order:

1. Users and group
2. Tunnel pool address object
3. Portal (`tunnel-access`, split tunnel on, routing address = internal LANs)
4. `vpn ssl settings`: cert, pool, source interface, auth rule, DNS, timeouts
5. Firewall policy `ssl.root` → `internal`, scoped to the group, NAT disabled
6. Optional: geo address object + `source-address` restriction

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

## 9. References
Fortinet Docs: *SSL VPN tunnel mode*, *SSL VPN settings CLI reference*, *Migration from SSL VPN tunnel mode to IPsec VPN*.
