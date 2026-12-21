"""Isolated OS credential operations. Never use keyring's automatic selection."""
import json
import logging
import sys

logging.disable(logging.CRITICAL)


def native_backend():
    if sys.platform == "linux":
        from keyring.backends.SecretService import Keyring
        return Keyring()
    if sys.platform == "darwin":
        from keyring.backends.macOS import Keyring
        return Keyring()
    if sys.platform == "win32":
        from keyring.backends.Windows import WinVaultKeyring
        vault = WinVaultKeyring()
        vault.persist = "local machine"
        return vault
    raise RuntimeError()


def perform(vault, operation, receiver, secret):
    service = "A Sports App"
    if operation == "save":
        vault.set_password(service, receiver, secret)
    elif operation == "load":
        return vault.get_password(service, receiver) or ""
    elif operation == "delete":
        if vault.get_password(service, receiver) is not None:
            vault.delete_password(service, receiver)
    else:
        raise ValueError()
    return ""


try:
    request = json.load(sys.stdin)
    print(json.dumps(perform(native_backend(), *request)))
except Exception:
    sys.exit(1)
