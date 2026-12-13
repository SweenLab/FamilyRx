"""Exercise shipped dashboard in Chromium against the synthetic smoke-test installation."""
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
    expect(dashboard.get_by_role("article")).to_have_count(14)
    for action, field in [("Add medication","Medication name"),("Add condition","Condition name")]:
        dashboard.get_by_role("button", name=action, exact=True).click()
        dashboard.get_by_label(field,exact=True).fill("Dashboard fixture")
        dashboard.get_by_role("button", name="Save entry").click()
        expect(dashboard.get_by_text("Dashboard fixture",exact=True)).to_be_visible()
        dashboard.get_by_role("button",name="Back to dashboard").click()
    page.set_viewport_size({"width":390,"height":844})
    expect(dashboard.get_by_role("article",name="Medications",exact=True)).to_be_visible()
    assert page.evaluate("document.documentElement.scrollWidth <= innerWidth")
    dashboard.get_by_role("button",name="View medications",exact=True).click()
    expect(dashboard.get_by_text("Dashboard fixture",exact=True)).to_be_visible()
    assert not errors, errors
    browser.close()
