"""Checks that Apple accepts the App Store Connect API key, before the TestFlight build starts.

Usage: asc_check.py <key .p8 path> <key id> <issuer id> <bundle id>...
Prints Apple's answer (status codes and Apple's error text only, never the key or the token) and
which of the bundle ids are registered. Exits 1 when Apple refuses the key, so the job stops
with a clear reason instead of a vague signing error 10 minutes later.
Standard library only; the signature is made by the openssl command of the CI Mac.
"""
import base64
import json
import subprocess
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

API = "https://api.appstoreconnect.apple.com/v1"


def b64url(data: bytes) -> str:
    return base64.urlsafe_b64encode(data).rstrip(b"=").decode()


def der_to_raw(der: bytes) -> bytes:
    """openssl gives an ECDSA signature as DER (SEQUENCE of r and s); a JWT wants r || s."""
    if der[0] != 0x30:
        raise ValueError("unexpected signature format")
    i = 2 if der[1] < 0x80 else 2 + (der[1] & 0x7F)
    parts = []
    for _ in range(2):
        if der[i] != 0x02:
            raise ValueError("unexpected signature format")
        length = der[i + 1]
        value = der[i + 2:i + 2 + length].lstrip(b"\x00")
        parts.append(value.rjust(32, b"\x00"))
        i += 2 + length
    return parts[0] + parts[1]


def token(key_path: str, key_id: str, issuer: str) -> str:
    now = int(time.time())
    header = b64url(json.dumps({"alg": "ES256", "kid": key_id, "typ": "JWT"}).encode())
    payload = b64url(json.dumps({"iss": issuer, "iat": now, "exp": now + 600,
                                 "aud": "appstoreconnect-v1"}).encode())
    signing_input = f"{header}.{payload}".encode()
    der = subprocess.run(["openssl", "dgst", "-sha256", "-sign", key_path],
                         input=signing_input, capture_output=True, check=True).stdout
    return f"{header}.{payload}.{b64url(der_to_raw(der))}"


def get(path: str, bearer: str):
    request = urllib.request.Request(f"{API}{path}", headers={"Authorization": f"Bearer {bearer}"})
    try:
        with urllib.request.urlopen(request, timeout=30) as response:
            return response.status, json.load(response)
    except urllib.error.HTTPError as error:
        try:
            body = json.load(error)
        except Exception:
            body = {}
        return error.code, body


def main() -> int:
    key_path, key_id, issuer, *bundle_ids = sys.argv[1:]
    try:
        bearer = token(key_path, key_id, issuer)
    except Exception as error:
        print(f"::error::The API key file could not be used to sign ({type(error).__name__}). "
              "Check the ASC_KEY_P8 secret: the whole .p8 text, BEGIN and END lines included.")
        return 1

    query = urllib.parse.urlencode({"filter[identifier]": ",".join(bundle_ids), "limit": "200"})
    status, body = get(f"/bundleIds?{query}", bearer)
    if status != 200:
        print(f"::error::Apple refused the App Store Connect API key (HTTP {status}).")
        for item in body.get("errors", []):
            print(f"  {item.get('code')}: {item.get('title')} - {item.get('detail')}")
        print("  401: the key was revoked or the secrets ASC_KEY_ID / ASC_ISSUER_ID / ASC_KEY_P8 do not match.")
        print("  403: usually an agreement to accept: App Store Connect > Business, or the Account page of")
        print("       developer.apple.com (only the Account Holder can accept it).")
        return 1

    found = {item["attributes"]["identifier"] for item in body.get("data", [])}
    print("Apple accepted the App Store Connect API key.")
    for bundle_id in bundle_ids:
        state = "registered" if bundle_id in found else "not registered yet (Xcode registers it while signing)"
        print(f"  {bundle_id}: {state}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
