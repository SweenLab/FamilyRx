"""Exercise shipped dashboard in Chromium against the synthetic smoke-test installation."""
import json
from playwright.sync_api import sync_playwright, expect

with sync_playwright() as driver:
    browser = driver.chromium.launch()
    page = browser.new_page()
    errors = []
    page.on("pageerror", lambda exc: errors.append(str(exc)))
    page.goto("http://localhost:8080")
    page.get_by_label("Username").fill("ci_admin")
    page.get_by_label("Password", exact=True).fill("synthetic-ci-only")
    page.get_by_role("button", name="Sign in").click()
    dashboard = page.get_by_role("region", name="Medical dashboard")
    nav = dashboard.get_by_role("navigation",name="Profile sections")
    expect(nav.get_by_role("button")).to_have_count(12)
    expect(nav.get_by_role("button",name="Preferred hospitals",exact=True)).to_have_count(0)
    expect(nav.get_by_role("button",name="Accessibility and communication",exact=True)).to_have_count(0)
    expect(nav.get_by_role("button",name="Critical precautions",exact=True)).to_have_count(0)
    expect(dashboard.get_by_role("article")).to_have_count(4)
    expect(dashboard.get_by_role("article",name="Critical precautions",exact=True)).to_have_count(0)
    for section_button in nav.get_by_role("button").all()[1:]:
        name = section_button.inner_text()
        section_button.click()
        expect(dashboard.get_by_role("heading",name=name,exact=True).last).to_be_visible()
    nav.get_by_role("button",name="Overview",exact=True).click()
    for action, field in [("Add medication","Medication name"),("Add condition","Condition name")]:
        dashboard.get_by_role("button", name=action, exact=True).click()
        dashboard.get_by_label(field,exact=True).fill("Dashboard fixture")
        if action == "Add condition":
            expect(dashboard.get_by_label("Condition status",exact=True)).to_have_value("Active")
            expect(dashboard.get_by_label("Managing provider",exact=True)).to_have_value("")
        dashboard.get_by_role("button", name="Save entry").click()
        expect(dashboard.locator("strong").filter(has_text="Dashboard fixture")).to_be_visible()
        expect(dashboard.get_by_role("button",name="Back to dashboard")).to_have_count(0)
        nav.get_by_role("button",name="Overview",exact=True).click()
    dashboard.get_by_role("button", name="Add condition", exact=True).click()
    dashboard.get_by_label("Condition name",exact=True).fill("Second fixture; with punctuation")
    dashboard.get_by_role("button",name="Save entry").click()
    expect(dashboard.locator("strong").filter(has_text="Second fixture; with punctuation")).to_be_visible()
    for section_name, field, person in [("Care providers","Provider name","Dr Synthetic"),("Pharmacies","Pharmacy name","Fixture Pharmacy")]:
        nav.get_by_role("button",name=section_name,exact=True).click()
        dashboard.get_by_role("button",name="Add provider" if section_name=="Care providers" else "Add pharmacy",exact=True).click()
        dashboard.get_by_label(field,exact=True).fill(person)
        if section_name == "Care providers":
            dashboard.get_by_label("Specialty",exact=True).select_option("Cardiology")
        dashboard.get_by_role("button",name="Save entry").click()
        expect(dashboard.get_by_text(person,exact=True)).to_be_visible()
        if section_name == "Care providers":
            provider = dashboard.get_by_role("listitem").filter(has=page.locator("strong",has_text=person))
            provider.get_by_role("button",name="Edit entry").click()
            expect(dashboard.get_by_label("Specialty",exact=True)).to_have_value("Cardiology")
            dashboard.get_by_label("Specialty",exact=True).select_option("other")
            dashboard.get_by_label("Custom specialty",exact=True).fill("Synthetic custom specialty")
            dashboard.get_by_role("button",name="Save entry").click()
            provider.get_by_role("button",name="Edit entry").click()
            expect(dashboard.get_by_label("Custom specialty",exact=True)).to_have_value("Synthetic custom specialty")
            dashboard.get_by_role("button",name="Cancel",exact=True).click()
    nav.get_by_role("button",name="Medical conditions",exact=True).click()
    dashboard.get_by_role("button",name="Add condition",exact=True).click()
    dashboard.get_by_label("Condition name",exact=True).fill("Managed condition fixture")
    expect(dashboard.get_by_label("Condition status",exact=True)).to_have_value("Active")
    dashboard.get_by_label("Managing provider",exact=True).select_option("Dr Synthetic")
    dashboard.get_by_role("button",name="Save entry").click()
    condition = dashboard.get_by_role("listitem").filter(has=page.locator("strong",has_text="Managed condition fixture"))
    condition.get_by_role("button",name="Edit entry").click()
    expect(dashboard.get_by_label("Condition status",exact=True)).to_have_value("Active")
    expect(dashboard.get_by_label("Managing provider",exact=True)).to_have_value("Dr Synthetic")
    dashboard.get_by_label("Condition status",exact=True).select_option("Resolved")
    dashboard.get_by_role("button",name="Save entry").click()
    condition.get_by_role("button",name="Edit entry").click()
    expect(dashboard.get_by_label("Condition status",exact=True)).to_have_value("Resolved")
    expect(dashboard.get_by_label("Managing provider",exact=True)).to_have_value("Dr Synthetic")
    dashboard.get_by_role("button",name="Cancel",exact=True).click()
    nav.get_by_role("button",name="Overview",exact=True).click()
    dashboard.get_by_role("button", name="Add medication", exact=True).click()
    with page.expect_response(lambda r: r.url.endswith("/catalogs/rxnorm/search")) as lookup:
        dashboard.get_by_label("Medication name", exact=True).fill("metoprolol suc")
    matches = lookup.value.json()
    match = matches[0]
    assert "metoprolol succinate ER" in match["label"] and "mg" not in match["label"]
    assert match["code"] == ""
    assert len({item["label"] for item in matches}) == len(matches)
    choice = dashboard.get_by_role("list", name="Medication name suggestions").get_by_role("button").first
    expect(choice).to_have_text(match["label"])
    choice.click()
    expect(dashboard.get_by_label("Medication name",exact=True)).to_have_value(match["label"])
    strengths = {o["strength"] for o in match["forms"]}
    assert "25 mg" in strengths and "100 mg" in strengths
    dashboard.get_by_label("Strength / dose",exact=True).fill("25 mg")
    form = dashboard.get_by_label("Form",exact=True)
    expect(form).to_have_value("")
    options = [o for o in match["forms"] if o["strength"]=="25 mg"]
    assert {o["label"] for o in options} >= {"Tablet","Capsule"}
    dose = dashboard.get_by_label("Prescribed dose",exact=True)
    expect(dose).to_have_value("")
    dose.select_option("1/2")
    assert dose.bounding_box()["y"] < form.bounding_box()["y"]
    form.select_option("Tablet")
    route = dashboard.get_by_label("Route",exact=True)
    expect(route).to_have_value("")
    route.select_option("Oral")
    indications = dashboard.get_by_role("group",name="Indication (select all that apply)")
    indications.get_by_label("Dashboard fixture",exact=True).check()
    indications.get_by_label("Second fixture; with punctuation",exact=True).check()
    dashboard.get_by_label("Prescriber",exact=True).select_option("Dr Synthetic")
    dashboard.get_by_label("Pharmacy",exact=True).select_option("Fixture Pharmacy")
    dashboard.get_by_label("Morning",exact=True).check()
    dashboard.get_by_label("Evening",exact=True).check()
    dashboard.get_by_label("With meals",exact=True).check()
    expect(dashboard.get_by_label("Medication status",exact=True)).to_have_value("Active")
    frequency = dashboard.get_by_label("Frequency",exact=True)
    expect(frequency).to_have_value("")
    frequency.select_option("Twice a day")
    frequency.select_option("custom")
    dashboard.get_by_label("Custom frequency",exact=True).fill("Every other morning")
    with page.expect_request(lambda r: r.url.endswith("/dashboard/medications") and r.method=="POST") as save:
        dashboard.get_by_role("button", name="Save entry").click()
    assert save.value.post_data_json["catalog_code"] == next(o["code"] for o in options if o["label"]=="Tablet")
    assert save.value.post_data_json["fields"]["form"] == "Tablet"
    assert save.value.post_data_json["fields"]["dose"] == "1/2"
    assert save.value.post_data_json["fields"]["route"] == "Oral"
    assert save.value.post_data_json["fields"]["prescriber"] == "Dr Synthetic"
    assert save.value.post_data_json["fields"]["pharmacy"] == "Fixture Pharmacy"
    assert json.loads(save.value.post_data_json["fields"]["indication"]) == ["Dashboard fixture", "Second fixture; with punctuation"]
    assert save.value.post_data_json["fields"]["status"] == "Active"
    assert save.value.post_data_json["fields"]["timing"] == "Morning; Evening; With meals"
    assert save.value.post_data_json["fields"]["frequency"] == "Every other morning"
    expect(dashboard.get_by_text(match["label"],exact=True)).to_be_visible()

    medication = dashboard.get_by_role("listitem").filter(has=page.locator("strong",has_text=match["label"]))
    medication.get_by_role("button",name="Edit entry").click()
    indications = dashboard.get_by_role("group",name="Indication (select all that apply)")
    expect(indications.get_by_label("Dashboard fixture",exact=True)).to_be_checked()
    expect(indications.get_by_label("Second fixture; with punctuation",exact=True)).to_be_checked()
    indications.get_by_label("Second fixture; with punctuation",exact=True).uncheck()
    dashboard.get_by_role("button",name="Save entry").click()
    medication.get_by_role("button",name="Edit entry").click()
    # The single-selection encoding is identical to existing legacy records.
    expect(indications.get_by_label("Dashboard fixture",exact=True)).to_be_checked()
    expect(indications.get_by_label("Second fixture; with punctuation",exact=True)).not_to_be_checked()
    indications.get_by_label("Dashboard fixture",exact=True).uncheck()
    dashboard.get_by_role("button",name="Save entry").click()
    medication.get_by_role("button",name="Edit entry").click()
    expect(indications.get_by_role("checkbox",checked=True)).to_have_count(0)
    dashboard.get_by_role("button",name="Cancel",exact=True).click()
    nav.get_by_role("button",name="Overview",exact=True).click()
    nav.get_by_role("button",name="Allergies and intolerances",exact=True).click()
    dashboard.get_by_role("button",name="Add allergy or intolerance",exact=True).click()
    dashboard.get_by_label("Allergen",exact=True).fill("Synthetic allergen")
    for field in ["Classification", "Severity"]:
        expect(dashboard.get_by_label(field,exact=True).locator('option[value="Unknown"]')).to_have_count(0)
    dashboard.get_by_label("Classification",exact=True).select_option("Allergy")
    dashboard.get_by_label("Severity",exact=True).select_option("Mild")
    expect(dashboard.get_by_label("Status",exact=True)).to_have_count(0)
    reactions = dashboard.get_by_role("group",name="Reaction (select all that apply)")
    reactions.get_by_label("Rash",exact=True).check()
    reactions.get_by_label("Itching",exact=True).check()
    reactions.get_by_label("Other reaction",exact=True).fill("Custom fixture; punctuation")
    reactions.get_by_role("button",name="Add reaction",exact=True).click()
    dashboard.get_by_role("button",name="Save entry").click()
    allergy = dashboard.get_by_role("listitem").filter(has=page.locator("strong",has_text="Synthetic allergen"))
    expect(allergy.get_by_text("Rash; Itching; Custom fixture; punctuation",exact=True)).to_be_visible()
    allergy.get_by_role("button",name="Edit entry").click()
    for value in ["Rash","Itching","Custom fixture; punctuation"]:
        expect(reactions.get_by_label(value,exact=True)).to_be_checked()
        reactions.get_by_label(value,exact=True).uncheck()
    dashboard.get_by_role("button",name="Save entry").click()
    allergy.get_by_role("button",name="Edit entry").click()
    expect(reactions.get_by_role("checkbox",checked=True)).to_have_count(0)
    dashboard.get_by_role("button",name="Cancel",exact=True).click()
    page.set_viewport_size({"width":390,"height":844})
    expect(dashboard.get_by_role("article",name="Medications",exact=True)).to_be_visible()
    assert page.evaluate("document.documentElement.scrollWidth <= innerWidth")
    dashboard.get_by_role("button",name="Sections",exact=True).click()
    nav.get_by_role("button",name="Medications",exact=True).click()
    expect(dashboard.locator("strong").filter(has_text="Dashboard fixture")).to_be_visible()
    title = dashboard.get_by_role("heading",name="Medications",exact=True).bounding_box()
    button = dashboard.get_by_role("button",name="Add medication",exact=True).bounding_box()
    assert button["x"] >= title["x"] + title["width"]
    assert abs((button["y"] + button["height"]/2) - (title["y"] + title["height"]/2)) < 2
    dashboard.get_by_role("button",name="Sections",exact=True).click()
    nav.get_by_role("button",name="Overview",exact=True).click()
    expect(dashboard.get_by_role("heading",name="Profile overview")).to_be_visible()
    assert not errors, errors
    browser.close()
