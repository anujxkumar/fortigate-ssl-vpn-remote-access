# FortiGate SSL VPN: GUI step by step (FortiOS 7.0–7.4)

## 1. Certificate
**System → Certificates → Import → Local Certificate** (PKCS#12 or cert + key) for `vpn.contoso.com`, including the chain. Avoid `Fortinet_Factory` in production.

## 2. Users and group
- Local users: **User & Authentication → User Definition → Create New** (prefer LDAP/SAML).
- **User Groups → Create New** `GRP-SSLVPN-Users` with the members (or the remote LDAP group / SAML group).

### Optional: SAML with Microsoft Entra ID (MFA via Conditional Access)
1. Entra → Enterprise apps → **FortiGate SSL VPN** gallery app → SAML:
   - Identifier `https://vpn.contoso.com:<port>/remote/saml/metadata`
   - Reply URL `https://vpn.contoso.com:<port>/remote/saml/login`
   - Sign-on URL `https://vpn.contoso.com:<port>/remote/saml/login`
   - Logout URL `https://vpn.contoso.com:<port>/remote/saml/logout`
   - Add a **group claim** (security groups, Group ID) if you map Entra groups to FortiGate groups.
2. FortiGate: **User & Authentication → Single Sign-On → Create New** (SAML), paste the Entra IdP entity ID, SSO/SLO URLs and certificate; username attribute = the name claim; group attribute = groups.
3. Create a user group of type **Firewall** with the SAML server as a remote member, filtered on the Entra group object ID.
4. Conditional Access: require MFA for the FortiGate SSL VPN app.

## 3. Address objects
**Policy & Objects → Addresses:** internal subnets the users may reach; a geography object per allowed country → group `GEO-SSLVPN-Allowed`.

## 4. Portal
**VPN → SSL-VPN Portals → Create New** `tunnel-access`: **Tunnel Mode** on; **Enable Split Tunneling** = *Enabled based on policy destination* (or routing address = internal subnets); Source IP pool = `SSLVPN_TUNNEL_ADDR1` or a custom range; **Web mode** off unless needed.

## 5. SSL-VPN settings
**VPN → SSL-VPN Settings**:
| Setting | Value |
|---|---|
| Listen on interface | wan1 |
| Listen on port | 443 (or 10443 if 443 is used by something else) |
| Restrict access | **Limit access to specific hosts** → `GEO-SSLVPN-Allowed` |
| Idle timeout | 3600–7200 s |
| Server certificate | your public cert |
| DNS server | internal DNS; DNS suffix |
| Authentication/Portal mapping | `GRP-SSLVPN-Users` → `tunnel-access`; All Other Users → **no access** portal |

## 6. Firewall policy
**Policy & Objects → Firewall Policy → Create New**: Incoming `SSL-VPN tunnel interface (ssl.root)`, Outgoing internal, Source = the pool **and** the user group, Destination = internal objects, Service = only what's needed, **NAT off**, security profiles (AV/IPS) on.

## 7. Hardening checklist
- [ ] MFA (FortiToken or SAML + Conditional Access)
- [ ] Public certificate, TLS 1.2+ only
- [ ] Geo restriction
- [ ] `login-attempt-limit` / `login-block-time` set
- [ ] "All Other Users/Groups" mapped to a no-access portal
- [ ] Firmware on a version without open SSL VPN PSIRT advisories (check Fortinet PSIRT before go-live)
- [ ] Log SSL VPN events to FortiAnalyzer/syslog

## 8. Test with FortiClient
New connection → SSL-VPN → remote gateway `vpn.contoso.com` (+ port) → (SAML: enable *Enable Single Sign On*) → connect → run [`Test-FortiVpnClient.ps1`](../scripts/Test-FortiVpnClient.ps1).
