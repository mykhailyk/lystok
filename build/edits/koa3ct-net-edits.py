#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
# koa3ct: Android 8.1 in a container that shares the Kindle's own network stack ("hostnet").
# The stock KOA3 kernel has no net namespaces, no veth/tun and no IPv6, so Android must never
# change the Kindle's interfaces, routes, ip rules or firewall (netd's init flushed INPUT and the
# routing policy, the Kindle lost Wi-Fi and SSH). Ported from VeraDroid's 7.1 "vdhostnet" patches
# (GPL-3.0-or-later, android/small-patches.py + VdHostNet.java), adapted to 8.1 sources.
# Exact string replacement; stops with an error when an anchor is missing. Idempotent.
# Usage (inside the overlay, cwd = AOSP root): python3 koa3ct-net-edits.py
import os, sys

HN = 'koa3HostNet()'
PATCHES = [
    # ---- netd: hostnet switch (ro.koa3.container=1) ----
    ("system/netd/server/NetdConstants.cpp",
     "#include <cutils/log.h>\n",
     "#include <cutils/log.h>\n#include <cutils/properties.h>\n"),
    ("system/netd/server/NetdConstants.cpp",
     "int execIptablesRestoreWithOutput(IptablesTarget target, const std::string& commands,\n"
     "                                  std::string *output) {\n",
     "// koa3ct: Android shares the Kindle's network stack (no net namespace on the stock kernel)\n"
     "bool koa3HostNet() {\n"
     "    static int cached = -1;\n"
     "    if (cached < 0) {\n"
     "        char v[PROPERTY_VALUE_MAX];\n"
     "        property_get(\"ro.koa3.container\", v, \"0\");\n"
     "        cached = !strcmp(v, \"1\");\n"
     "    }\n"
     "    return cached;\n"
     "}\n\n"
     "int execIptablesRestoreWithOutput(IptablesTarget target, const std::string& commands,\n"
     "                                  std::string *output) {\n"
     "    if (koa3HostNet()) {  // koa3ct: never touch the Kindle's firewall\n"
     "        if (output) output->clear();\n"
     "        return 0;\n"
     "    }\n"),
    ("system/netd/server/NetdConstants.h",
     "bool isIfaceName(const std::string& name);\n",
     "bool isIfaceName(const std::string& name);\n"
     "bool koa3HostNet();  // koa3ct: Android shares the Kindle's network stack\n"),
    # ---- netd: routing policy and routes belong to the Kindle ----
    ("system/netd/server/RouteController.cpp",
     "int RouteController::Init(unsigned localNetId) {\n    if (int ret = flushRules()) {",
     "int RouteController::Init(unsigned localNetId) {\n"
     "    if (koa3HostNet()) return 0;  // koa3ct: leave the Kindle's routing alone\n"
     "    if (int ret = flushRules()) {"),
    ("system/netd/server/RouteController.cpp",
     "                                    const char* oif, uid_t uidStart, uid_t uidEnd) {\n"
     "    // Ensure that if you set a bit in the fwmark",
     "                                    const char* oif, uid_t uidStart, uid_t uidEnd) {\n"
     "    if (koa3HostNet()) return 0;  // koa3ct: leave the Kindle's routing alone\n"
     "    // Ensure that if you set a bit in the fwmark"),
    ("system/netd/server/RouteController.cpp",
     "                                     const char* destination, const char* nexthop) {\n"
     "    // At least the destination must be non-null.",
     "                                     const char* destination, const char* nexthop) {\n"
     "    if (koa3HostNet()) return 0;  // koa3ct: leave the Kindle's routing alone\n"
     "    // At least the destination must be non-null."),
    # modifyIpRule is a no-op above; this loop deletes until ENOENT and would never end.
    ("system/netd/server/RouteController.cpp",
     "WARN_UNUSED_RESULT int clearTetheringRules(const char* inputInterface) {\n    int ret = 0;\n",
     "WARN_UNUSED_RESULT int clearTetheringRules(const char* inputInterface) {\n"
     "    if (koa3HostNet()) return 0;  // koa3ct: see modifyIpRule\n"
     "    int ret = 0;\n"),
    ("system/netd/server/RouteController.cpp",
     "WARN_UNUSED_RESULT int flushRoutes(uint32_t table) {\n",
     "WARN_UNUSED_RESULT int flushRoutes(uint32_t table) {\n"
     "    if (koa3HostNet()) return 0;  // koa3ct: leave the Kindle's routing alone\n"),
    # ---- netd: interfaces are the Kindle's own (wlan0): reading is fine, changing is not ----
    ("system/netd/server/CommandListener.cpp",
     "        cli->sendMsg(ResponseCode::CommandSyntaxError, \"Missing argument\", false);\n"
     "        return 0;\n    }\n\n    if (!strcmp(argv[1], \"list\")) {\n",
     "        cli->sendMsg(ResponseCode::CommandSyntaxError, \"Missing argument\", false);\n"
     "        return 0;\n    }\n\n"
     "    if (koa3HostNet() && strcmp(argv[1], \"list\") && strcmp(argv[1], \"getcfg\")) {\n"
     "        cli->sendMsg(ResponseCode::CommandOkay, \"koa3ct hostnet: interface left unchanged\", false);\n"
     "        return 0;\n    }\n\n"
     "    if (!strcmp(argv[1], \"list\")) {\n"),
    # ---- Ethernet service: register the Kindle's wlan0 as it is, never DHCP / reconfigure it ----
    ("frameworks/opt/net/ethernet/java/com/android/server/ethernet/EthernetNetworkFactory.java",
     "    private static String mIfaceMatch = \"\";\n",
     "    private static String mIfaceMatch = \"\";\n"
     "    private Thread mKoa3Wait;  // koa3ct hostnet: waits for the Kindle to configure wlan0\n"),
    ("frameworks/opt/net/ethernet/java/com/android/server/ethernet/EthernetNetworkFactory.java",
     "    private void stopIpManager() {\n        if (mIpManager != null) {",
     "    private void stopIpManager() {\n"
     "        if (mKoa3Wait != null) {  // koa3ct\n"
     "            mKoa3Wait.interrupt();\n"
     "            mKoa3Wait = null;\n"
     "        }\n"
     "        if (mIpManager != null) {"),
    ("frameworks/opt/net/ethernet/java/com/android/server/ethernet/EthernetNetworkFactory.java",
     "        IpConfiguration config = mEthernetManager.getConfiguration();\n\n"
     "        if (config.getIpAssignment() == IpAssignment.STATIC) {",
     "        if (Koa3HostNet.enabled()) {  // koa3ct: Android shares the Kindle's own wlan0\n"
     "            // mIpManager stays null in hostnet mode, so maybeStartIpManager() calls us again while\n"
     "            // connected; a second onIpLayerStarted() then tears the live agent down (17:21 run)\n"
     "            if (mKoa3Wait != null || mNetworkAgent != null) return;\n"
     "            mNetworkInfo.setDetailedState(DetailedState.OBTAINING_IPADDR, null, mHwAddr);\n"
     "            final String hostIface = mIface;\n"
     "            final Thread[] self = new Thread[1];\n"
     "            self[0] = new Thread(() -> {\n"
     "                final LinkProperties lp = Koa3HostNet.waitForKindle(hostIface);\n"
     "                mHandler.post(() -> {\n"
     "                    if (mKoa3Wait != self[0]) return;\n"
     "                    mKoa3Wait = null;\n"
     "                    if (lp != null && hostIface.equals(mIface)) onIpLayerStarted(lp);\n"
     "                });\n"
     "            }, \"Koa3HostNet\");\n"
     "            mKoa3Wait = self[0];\n"
     "            self[0].start();\n"
     "            return;\n"
     "        }\n\n"
     "        IpConfiguration config = mEthernetManager.getConfiguration();\n\n"
     "        if (config.getIpAssignment() == IpAssignment.STATIC) {"),
    ("frameworks/opt/net/ethernet/java/com/android/server/ethernet/EthernetNetworkFactory.java",
     "        mIfaceMatch = context.getResources().getString(\n"
     "                com.android.internal.R.string.config_ethernet_iface_regex);\n",
     "        mIfaceMatch = context.getResources().getString(\n"
     "                com.android.internal.R.string.config_ethernet_iface_regex);\n"
     "        final String koa3Iface = Koa3HostNet.iface();  // koa3ct: shared Kindle network\n"
     "        if (koa3Iface != null) mIfaceMatch = java.util.regex.Pattern.quote(koa3Iface);\n"),
    # ---- libcore: the KOA3 kernel has no IPv6 at all ----
    ("libcore/ojluni/src/main/native/net_util_md.c",
     "#include <errno.h>\n#include <string.h>\n",
     "#include <errno.h>\n#include <string.h>\n#include <unistd.h>  /* koa3ct: close() for the IPv6 probe */\n"),
    ("libcore/ojluni/src/main/native/net_util_md.c",
     "    // This one below is problematic, will fail without proper permissions\n",
     "    /* koa3ct: the stock Kindle kernel has no IPv6: say so, java.net then uses AF_INET sockets */\n"
     "    fd = socket(AF_INET6, SOCK_DGRAM | SOCK_CLOEXEC, 0);\n"
     "    if (fd < 0) {\n        if (errno == EAFNOSUPPORT) return JNI_FALSE;\n    } else {\n        close(fd);\n    }\n"
     "    // This one below is problematic, will fail without proper permissions\n"),
]
# IPv6-only socket options on IPv4 sockets: ignore "not supported" (IoBridge sets both families).
for opt in ("IPV6_MULTICAST_HOPS", "IPV6_UNICAST_HOPS", "IPV6_TCLASS"):
    PATCHES.append((
        "libcore/luni/src/main/java/libcore/io/IoBridge.java",
        "            Libcore.os.setsockoptInt(fd, IPPROTO_IPV6, %s, (Integer) value);\n" % opt,
        "            try {\n"
        "                Libcore.os.setsockoptInt(fd, IPPROTO_IPV6, %s, (Integer) value);\n"
        "            } catch (ErrnoException e) {\n"
        "                if (e.errno != ENOPROTOOPT && e.errno != EOPNOTSUPP && e.errno != EINVAL) throw e;  // koa3ct: IPv4-only kernel\n"
        "            }\n" % opt))
# java.net / OkHttp create every socket as AF_INET6 (dual stack); this kernel answers EAFNOSUPPORT,
# so all Java networking failed (Aurora Store). Fall back to AF_INET; connect/bind/sendto already
# retry with an IPv4 sockaddr on EAFNOSUPPORT (NET_IPV4_FALLBACK). Same as VeraDroid's 7.1 patch.
PATCHES.append((
    "libcore/luni/src/main/java/libcore/io/IoBridge.java",
    "            fd = Libcore.os.socket(domain, type, protocol);\n\n            return fd;\n",
    "            try {\n"
    "                fd = Libcore.os.socket(domain, type, protocol);\n"
    "            } catch (ErrnoException e) {\n"
    "                if (e.errno != EAFNOSUPPORT || domain != AF_INET6) throw e;\n"
    "                fd = Libcore.os.socket(AF_INET, type, protocol);  // koa3ct: kernel without IPv6\n"
    "            }\n\n            return fd;\n"))
# ...and bind() to the IPv6 wildcard "::" (Java's anyLocalAddress) on such an AF_INET socket:
# retry with INADDR_ANY.
PATCHES.append((
    "libcore/luni/src/main/native/libcore_io_Linux.cpp",
    "            _rc = NET_FAILURE_RETRY(jni_env, return_type, syscall_name, java_fd, ##args, _sa, _salen); \\\n"
    "        } \\\n"
    "    } while (0); \\\n",
    "            _rc = NET_FAILURE_RETRY(jni_env, return_type, syscall_name, java_fd, ##args, _sa, _salen); \\\n"
    "        } else if (_rc == -1 && errno == EAFNOSUPPORT && _salen && _sa->sa_family == AF_INET6 && \\\n"
    "                   IN6_IS_ADDR_UNSPECIFIED(&reinterpret_cast<sockaddr_in6*>(_sa)->sin6_addr)) { \\\n"
    "            /* koa3ct: IPv4-only kernel, \"::\" on an AF_INET socket means INADDR_ANY */ \\\n"
    "            (jni_env)->ExceptionClear(); \\\n"
    "            sockaddr_in _s4; memset(&_s4, 0, sizeof(_s4)); \\\n"
    "            _s4.sin_family = AF_INET; _s4.sin_port = htons(port); _s4.sin_addr.s_addr = htonl(INADDR_ANY); \\\n"
    "            _rc = NET_FAILURE_RETRY(jni_env, return_type, syscall_name, java_fd, ##args, \\\n"
    "                                    reinterpret_cast<sockaddr*>(&_s4), sizeof(_s4)); \\\n"
    "        } \\\n"
    "    } while (0); \\\n"))
PATCHES += [
    # netd timeouts must never take system_server down (VeraDroid field report)
    ("frameworks/base/services/core/java/com/android/server/connectivity/PermissionMonitor.java",
     "        } catch (RemoteException e) {\n            loge(\"Exception when updating permissions: \" + e);\n        }",
     "        } catch (RemoteException | IllegalStateException e) { // koa3ct: never crash on netd timeout\n"
     "            loge(\"Exception when updating permissions: \" + e);\n        }"),
    # The koa3 product does not build RenderScript; zygote aborts preloading a missing public lib.
    ("system/core/rootdir/etc/public.libraries.android.txt", "libRS.so\n", ""),
]

for rel, old, new in PATCHES:
    s = open(rel, encoding="utf-8").read()
    if new and new in s:
        print("already:", rel); continue
    if old not in s:
        if not new:
            print("already:", rel); continue
        sys.exit("ERROR: anchor not found in %s:\n%s" % (rel, old[:120]))
    open(rel, "w", encoding="utf-8").write(s.replace(old, new, 1))
    print("patched:", rel)

# Koa3HostNet.java next to EthernetNetworkFactory (same package)
src = os.path.join(os.path.dirname(os.path.abspath(__file__)), "Koa3HostNet.java")
dst = "frameworks/opt/net/ethernet/java/com/android/server/ethernet/Koa3HostNet.java"
data = open(src, encoding="utf-8").read()
if not os.path.exists(dst) or open(dst, encoding="utf-8").read() != data:
    open(dst, "w", encoding="utf-8").write(data)
    print("installed:", dst)
