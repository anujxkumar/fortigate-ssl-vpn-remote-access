# Migrating from SSL VPN tunnel mode to IPsec IKEv2 dial-up

FortiOS 7.6 removes SSL VPN tunnel mode on many models, and Fortinet recommends IPsec (IKEv2) for remote access. Plan the move before the next major upgrade.

## Plan
| Item | Decision |
|---|---|
| Client | FortiClient (VPN-only or EMS-managed) version that supports IKEv2 + your auth method |
| Authentication | EAP against the same user group (local/LDAP/RADIUS), or SAML where supported |
| Server auth | Certificate (public or internal CA) preferred over PSK |
| Address pool | A **new** range, so both VPNs can run in parallel during migration |
| Routing / split tunnel | Same internal subnets as today (`ipv4-split-include`) |
| Firewall policies | Copy the SSL VPN policies to the new tunnel interface |
| Ports | UDP 500/4500 inbound must be open upstream (ISP/hotel networks are fine in most cases; some guest Wi-Fi blocks UDP) |

## Steps
1. Build the IPsec dial-up from [`../configs/ipsec-ikev2-dialup.conf`](../configs/ipsec-ikev2-dialup.conf) alongside SSL VPN.
2. Push a second VPN profile to clients (EMS or a manual profile) named clearly, e.g. `Company VPN (new)`.
3. Pilot with IT + 10 users on different home networks for a week.
4. Move groups in waves; monitor **VPN → IPsec monitor** and logs.
5. When all users are on IPsec: disable SSL VPN (`config vpn ssl settings / set status disable`), remove its policies, and close the SSL VPN port.
6. Then upgrade to 7.6.

## Rollback
SSL VPN remains configured until step 5, so users can switch back to the old profile.
