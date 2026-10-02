#!/usr/bin/env python3
import os
import paramiko

HOST = "192.168.1.149"
USER = "adminuser"
PASS = os.environ.get("LANI_SSH_PASS", "")

t = paramiko.Transport((HOST, 22))
t.connect()
try:
    t.auth_none(USER)
except paramiko.BadAuthenticationType as e:
    print("allowed", e.allowed_types)
except Exception as e:
    print("auth_none", type(e).__name__, e)
t.close()

t2 = paramiko.Transport((HOST, 22))
t2.connect()
try:

    def handler(title, instructions, prompt_list):
        print("interactive prompts", prompt_list)
        return [PASS for _ in prompt_list]

    t2.auth_interactive(USER, handler)
    print("interactive OK")
except Exception as e:
    print("interactive FAIL", type(e).__name__, e)
t2.close()

t3 = paramiko.Transport((HOST, 22))
t3.connect()
try:
    t3.auth_password(USER, PASS)
    print("password OK")
except Exception as e:
    print("password FAIL", type(e).__name__, e)
t3.close()
