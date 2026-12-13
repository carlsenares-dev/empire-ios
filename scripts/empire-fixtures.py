#!/usr/bin/env python3
"""Generate fictional version 2 responses, preview data and approval cases offline."""
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1] / "Empire"
TEST = ROOT / "EmpireTests/ServerSamples"
PREVIEW = ROOT / "Empire/Preview Content"


def write(name, data, folder=TEST):
    folder.mkdir(parents=True, exist_ok=True)
    (folder / (name + ".json")).write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n")


def province(name, feature, live, mark=None):
    slug = name.lower()
    domain = slug + ".example.invalid" if slug != "mosaic" else ""
    return dict(slug=slug, name=name, domain=domain, url="https://" + domain if domain else "",
                logo=f"brand/{mark or slug}.webp", status="CONQUERED", blurb=feature,
                detail=dict(about=f"{name} sample workspace.", features=[feature], setup="Open the tour.",
                            wip=[], ideas=[], changelog=[]),
                state="open", live=live, app=slug + "://" if domain else None, install=None, access="granted")


def account(role, name, projects, addable):
    admin = role == "admin"
    return dict(version=2, me=dict(id="demo-" + role, name=name, admin=admin), projects=projects,
                addable=addable, pending=3 if admin else 0,
                chronicle=[dict(at=f"2024-02-{20-i:02d}", project=p["slug"],
                                text=f'{p["name"]} added a tour. {p["blurb"]}')
                           for i, p in enumerate(projects)],
                ideas=[dict(title="Tour cards", note="Add a practice step.")] if admin else [])


def main():
    money = province("Aresium", "Explore a sample budget.", "Four categories", "hermes")
    hunts = province("Arestemis", "Save favourite listings.", "Three new listings", "artemis")
    admin = account("admin", "Demo Admin", [
        money, province("Quill", "Collect poems.", "Two sonnets"), hunts,
        province("Lumen", "Mix light colours.", "Five palettes"),
        province("Mosaic", "Design tiles.", "Nine patterns"),
        province("Orbit", "Compare moons.", "Six diagrams")], [])
    soon = dict(money, state="coming-soon", live=None, access="none")
    member = account("member", "Demo Member",
                     [dict(hunts, live=None, install="https://apps.example.invalid/install")], [soon])
    new = account("new", "", [], [soon, dict(hunts, live=None, access="none")])
    requested = account("request", "Demo Reader", [], [soon, dict(hunts, live=None, access="requested")])
    write("empire.admin", admin, PREVIEW)
    write("empire.user", member, PREVIEW)
    write("empire.admin", admin)
    write("empire.member", member)
    write("empire.new-member", new)
    write("empire.requested", requested)
    write("access-request", dict(requested, me=new["me"]))
    approvals = [dict(id=f"demo-{i}", name=name, email=f"reader{i}@example.invalid",
                      created=f"2024-02-0{i+1} 12:00:00.000Z", requested=services,
                      approved=i == 0, verified=i != 2)
                 for i, (name, services) in enumerate([
                     ("Demo Reader", ["aresium", "orbit"]), ("Demo Writer", ["empire", "arestemis"]),
                     ("", ["aresium"])])]
    write("approvals", approvals)
    write("approval-decision", dict(ok=True, approvals=approvals[:2], pending=2))
    for code, message in dict(unauthorized="Sign in again.", no_access="Access required.",
                              admin_only="Administrator access required.", not_found="Account missing.",
                              unavailable="Try again later.", bad_request="Check this request.",
                              server_error="Unable to finish.").items():
        write("error." + code, dict(error=message, code=code))


if __name__ == "__main__":
    main()
