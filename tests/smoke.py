"""Black-box synthetic test, split across container replacement."""
import json
import http.cookiejar
import sys
import urllib.request
import urllib.error

base = "http://localhost:8080"
client = urllib.request.build_opener(urllib.request.HTTPCookieProcessor(http.cookiejar.CookieJar()))
def call(path, body=None, status=200):
    req = urllib.request.Request(base+"/api/v1/"+path, data=None if body is None else json.dumps(body).encode(),
        headers={"Origin": base, "Content-Type": "application/json", "X-FamilyRx-Request": "1"})
    try:
        response = client.open(req)
    except urllib.error.HTTPError as error:
        response = error
    assert response.status == status, (path, response.status, status)
    return json.load(response)

creds = {"username":"ci_admin","password":"synthetic-ci-only"}
call("health")
call("members",status=401)
if sys.argv[1]=="initial":
    assert not call("setup/status")["initialized"]
    call("setup/admin",{**creds,"setup_key":"synthetic-only"},201)
call("setup/admin",{**creds,"setup_key":"synthetic-only"},409)
call("auth/login",creds)
if sys.argv[1]=="initial":
    call("members",{"first_name":"Test","last_name":"Fixture"},201)
assert [r["last_name"] for r in call("members")]==["Fixture"]
call("auth/logout",{})
call("members",status=401)
assert b'id="root"' in client.open(base).read()
