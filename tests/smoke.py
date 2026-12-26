"""Black-box synthetic test, split across container replacement."""
import json
import http.cookiejar
import re
import subprocess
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
logs = subprocess.check_output(["docker","compose","logs","--no-color","familyrx"], text=True)
keys = re.findall(r"FamilyRx setup key: ([A-Za-z0-9_-]{43})", logs)
if sys.argv[1]=="initial":
    assert not call("setup/status")["initialized"]
    assert len(keys) == 1
    call("setup/admin",{**creds,"password":"short","setup_key":keys[0]},422)
    call("setup/admin",{**creds,"setup_key":"wrong"},403)
    call("setup/admin",{**creds,"setup_key":keys[0]},201)
else:
    assert not keys
call("setup/admin",{**creds,"setup_key":"synthetic-only"},409)
call("auth/login",creds)
if sys.argv[1]=="initial":
    call("members",{"first_name":"Test","last_name":"Fixture"},201)
assert [r["last_name"] for r in call("members")]==["Fixture"]
call("auth/logout",{})
call("members",status=401)
assert b'id="root"' in client.open(base).read()

if sys.argv[1]=="restored":
    call("auth/login",creds)
    admin = call("auth/me")
    first_profile = call("members")[0]
    assert first_profile["dob"] == "" and first_profile["blood_type"] == ""
    first = first_profile["id"]
    call(f"members/{first}/edit",{"first_name":"Test","last_name":"Fixture","dob":"2099-01-01","blood_type":"A+"},422)
    call(f"members/{first}/edit",{"first_name":"Test","last_name":"Fixture","dob":"1990-02-03","blood_type":"O+"})
    assert next(m for m in call("members") if m["id"]==first)["blood_type"] == "O+"
    second = call("members",{"first_name":"Second","last_name":"Fixture"},201)["id"]
    call(f"admin/users/{admin['id']}/links", {"home_member_id":first})
    viewer = {"username":"fixture_user","password":"sixsix"}
    call("admin/users",{**viewer,"password":"short","home_member_id":second,"grants":{second:"ro"}},422)
    uid = call("admin/users",{**viewer,"home_member_id":second,"grants":{second:"ro"}},201)["id"]
    call("auth/logout",{})
    call("auth/login",viewer)
    assert call("auth/me")["home_member_id"]==second
    assert [m["id"] for m in call("members")]==[second]
    call("admin/users",status=403)
    update={"first_name":"Updated","last_name":"Fixture"}
    call(f"members/{second}/edit",update,403)
    call(f"members/{first}/edit",update,404)
    call("auth/logout",{})
    call("auth/login",creds)
    assert call("auth/me")["home_member_id"]==first
    call(f"admin/users/{uid}/links",{"home_member_id":first,"grants":{second:"rw"}},422)
    call(f"admin/users/{uid}/links",{"home_member_id":second,"grants":{second:"rw"}})
    call("auth/logout",{})
    call("auth/login",viewer)
    call(f"members/{second}/edit",update)
    call("auth/logout",{})

if sys.argv[1]=="restored":
    call("auth/login",viewer)
    path=f"members/{second}/dashboard"
    sections=call(path)["sections"]
    assert len(sections)==14
    for s in sections:
        entry={"label":"Synthetic entry","fields":{}}
        created=call(path+"/"+s["key"],entry)
        call(path+"/"+s["key"],{**entry,**created,"label":"Updated fixture"})
    call(f"members/{first}/dashboard",status=404)
    call("auth/logout",{})
    call("auth/login",creds)
    call(f"admin/users/{uid}/links",{"home_member_id":second,"grants":{second:"ro"}})
    call("auth/logout",{})
    call("auth/login",viewer)
    assert all(s["items"][0]["version"]==2 for s in call(path)["sections"])
    call(path+"/notes",{"label":"Denied","fields":{}},403)
    current_med = next(s for s in call(path)["sections"] if s["key"]=="medications")["items"][0]
    assert call(path)["supports_entry_deletion"] is True
    call(path+"/medications/delete",{"id":current_med["id"],"version":current_med["version"]},403)
    call(f"members/{first}/dashboard/medications/delete",{"id":1,"version":1},404)
    call("auth/logout",{})
    call(path+"/medications/delete",{"id":1,"version":1},401)
    call("auth/login",creds)
    entry={"label":"Synthetic removal fixture","fields":{"status":"Active"}}
    other = call(f"members/{first}/dashboard/medications",entry)
    created = call(path+"/medications",entry)
    updated = call(path+"/medications",{**entry,**created,"label":"Updated removal fixture"})
    call(path+"/medications/delete",created,409)
    absent = {"id":created["id"]+1000,"version":1}
    call(path+"/medications/delete",absent,404)
    call(path+"/medications/delete",{"id":created["id"],"version":0},422)
    # Wrong section cannot affect a medication with the same local id.
    call(path+"/notes/delete",updated,404)
    assert call(path+"/medications/delete",updated)=={**updated,"deleted":True}
    med_items=lambda p: next(s for s in call(p)["sections"] if s["key"]=="medications")["items"]
    assert not any(r["id"]==created["id"] for r in med_items(path))
    assert any(r["id"]==other["id"] for r in med_items(f"members/{first}/dashboard"))
    call(path+"/medications/delete",updated,404)
    call(path+"/medications",{**entry,**updated},404)
    replacement=call(path+"/medications",{"label":"Synthetic replacement","fields":{}})
    assert replacement["id"]>created["id"]
    call("auth/logout",{})
    call("auth/login",viewer)
    import time
    for kind,query in [("rxnorm","metformin"),("icd10cm","diabetes"),("ndc","aspirin")]:
        for attempt in range(90):
            if call("catalogs/"+kind+"/search",{"query":query}):
                break
            state=call("catalogs/status")[kind]
            assert "failed" not in state["state"],(kind,state)
            time.sleep(2)
        else:
            raise AssertionError("Catalog search timed out: "+kind)
    for query, expected in [("bipolar",["Bipolar I disorder","Bipolar II disorder"]),("adhd",["ADHD"]),("tachycardia",["Tachycardia"]),("ptsd",["PTSD"])]:
        suggestions=call("catalogs/icd10cm/search",{"query":query})
        assert [item["label"] for item in suggestions]==expected
        assert all(item["code"]=="" for item in suggestions)
    albuterol = call("catalogs/rxnorm/search",{"query":"albuterol"})
    labels = [item["label"] for item in albuterol]
    assert len(labels) == len({label.casefold() for label in labels})
    assert all(not label.upper().startswith("NDA") for label in labels)
    call("auth/logout",{})
