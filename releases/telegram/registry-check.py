"""Verify GHCR manifests for one approved existing public package, no mutations."""
import base64
import hashlib
import json
import os
import re
import sys
import urllib.error
import urllib.parse
import urllib.request

REGISTRY = "https://ghcr.io"
PACKAGE = "axtrack/fast-mcp-telegram"
BASELINE = "c3779a2f-amd64"
BASELINE_DIGEST = "sha256:07b528cf9c759799f5f510f1ea2dce157f7fffe63ee79267ddd5414db11b8fca"
ACCEPT = ", ".join((
    "application/vnd.oci.image.manifest.v1+json",
    "application/vnd.docker.distribution.manifest.v2+json",
))


class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, *args, **kwargs):
        return None


open_url = urllib.request.build_opener(NoRedirect()).open


def get_token(credentials=None):
    query = urllib.parse.urlencode({"service": "ghcr.io", "scope": f"repository:{PACKAGE}:pull"})
    headers = {"Authorization": f"Basic {credentials}"} if credentials else {}
    endpoint = urllib.request.Request(f"{REGISTRY}/token?{query}", headers=headers)
    with open_url(endpoint, timeout=15) as result:
        token = json.load(result)["token"]
    if not isinstance(token, str) or not token:
        raise RuntimeError("Missing GHCR pull token")
    return token


def manifest(tag, token):
    endpoint = urllib.request.Request(
        f"{REGISTRY}/v2/{PACKAGE}/manifests/{tag}",
        headers={"Authorization": f"Bearer {token}", "Accept": ACCEPT},
    )
    try:
        with open_url(endpoint, timeout=15) as result:
            body = result.read()
            digest = "sha256:" + hashlib.sha256(body).hexdigest()
            if result.headers.get("Docker-Content-Digest") != digest:
                raise RuntimeError("Registry header and manifest bytes disagree")
            return digest
    except urllib.error.HTTPError as error:
        if error.code == 404:
            payload = json.load(error)
            if any(row.get("code") == "MANIFEST_UNKNOWN" for row in payload.get("errors", ())):
                return None
        raise


def main():
    mode, tag = sys.argv[1:3]
    if not re.fullmatch(r"[a-f0-9]{40}", tag):
        raise SystemExit("Full source SHA required")
    public = get_token()
    if manifest(BASELINE, public) != BASELINE_DIGEST:
        raise SystemExit("Existing public package baseline changed or unavailable")
    if mode == "preflight":
        credentials = base64.b64encode(
            f"{os.environ['GITHUB_ACTOR']}:{os.environ['GHCR_TOKEN']}".encode()
        ).decode()
        if manifest(tag, public) is not None or manifest(tag, get_token(credentials)) is not None:
            raise SystemExit("Tag already exists; refusing overwrite")
    elif mode == "verify":
        expected = sys.argv[3]
        if not re.fullmatch(r"sha256:[a-f0-9]{64}", expected) or manifest(tag, public) != expected:
            raise SystemExit("Pushed manifest digest is not anonymously readable or does not match")
        print(expected)
    else:
        raise SystemExit("Unknown registry check mode")


if __name__ == "__main__":
    try:
        main()
    except Exception as error:
        raise SystemExit(f"Registry verification failed closed: {type(error).__name__}") from None
