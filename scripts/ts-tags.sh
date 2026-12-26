#!/usr/bin/env bash
# Mihomo + Tailscale build tags:
# - with_gvisor enables Mihomo TUN gVisor stack and native type: tailscale adapter.
# - ts_omit_* strips telemetry and unused server subsystems to stay inside iOS 50 MiB Jetsam budget.
#   (Keep serve enabled because metacubex/tailscale tsnet references SetServeConfig/GetServeConfig.)
MEHO_GO_TAGS="with_gvisor,ts_omit_logtail,ts_omit_ssh,ts_omit_drive,ts_omit_taildrop,ts_omit_acme,ts_omit_aws,ts_omit_bird,ts_omit_cloud,ts_omit_dbus,ts_omit_desktop_sessions,ts_omit_doctor,ts_omit_flashappliance,ts_omit_kube,ts_omit_printer,ts_omit_qrcodes,ts_omit_relayserver,ts_omit_synology,ts_omit_systray,ts_omit_tap,ts_omit_tpm,ts_omit_webclient,ts_omit_advertiseexitnode,ts_omit_advertiseroutes,ts_omit_appconnectors,ts_omit_c2n,ts_omit_capture,ts_omit_cliconndiag,ts_omit_clientupdate,ts_omit_completion,ts_omit_netlog,ts_omit_outboundproxy,ts_omit_peerapiserver,ts_omit_portlist,ts_omit_posture,ts_omit_resolved,ts_omit_sdnotify,ts_omit_syslog,ts_omit_tailnetlock,ts_omit_wakeonlan"
