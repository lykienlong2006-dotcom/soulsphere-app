#!/usr/bin/env python3
"""Sửa dự án Android do `flutter create` sinh ra: thêm quyền và đặt minSdk 24 (FFmpegKit yêu cầu)."""
import re, sys

# 1. Quyền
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
    print("Quyền đã có, bỏ qua")
else:
    i = s.index("<application")
    s = s[:i] + PERMS.lstrip() + "    " + s[i:]
    open(p, "w", encoding="utf-8").write(s)
    print("Đã thêm quyền vào", p)

# 2. minSdk 24
for f, repl in (("android/app/build.gradle.kts", "minSdk = 24"), ("android/app/build.gradle", "minSdkVersion 24")):
    try:
        t = open(f, encoding="utf-8").read()
    except FileNotFoundError:
        continue
    t2 = re.sub(r"minSdk(?:Version)?\s*=?\s*flutter\.minSdkVersion", repl, t)
    if t2 != t:
        open(f, "w", encoding="utf-8").write(t2)
        print("Đã đặt minSdk 24 trong", f)
    else:
        print("Không tìm thấy dòng minSdk cần sửa trong", f, "(có thể đã đúng)")
