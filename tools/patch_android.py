#!/usr/bin/env python3
"""Thêm quyền camera/Bluetooth/Internet vào AndroidManifest.xml do `flutter create` sinh ra."""
import sys
p = "android/app/src/main/AndroidManifest.xml"
PERMS = """    <uses-permission android:name="android.permission.INTERNET"/>
    <uses-permission android:name="android.permission.CAMERA"/>
    <uses-permission android:name="android.permission.BLUETOOTH_SCAN" android:usesPermissionFlags="neverForLocation"/>
    <uses-permission android:name="android.permission.BLUETOOTH_CONNECT"/>
    <uses-permission android:name="android.permission.BLUETOOTH" android:maxSdkVersion="30"/>
    <uses-permission android:name="android.permission.BLUETOOTH_ADMIN" android:maxSdkVersion="30"/>
    <uses-permission android:name="android.permission.ACCESS_FINE_LOCATION" android:maxSdkVersion="30"/>
"""
s = open(p, encoding="utf-8").read()
if "BLUETOOTH_SCAN" in s:
    print("Quyền đã có, bỏ qua"); sys.exit(0)
i = s.index("<application")
s = s[:i] + PERMS.lstrip() + "    " + s[i:]
open(p, "w", encoding="utf-8").write(s)
print("Đã thêm quyền vào", p)
