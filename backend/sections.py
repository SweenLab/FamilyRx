"""Stable v1 dashboard section and field identifiers; values are user-entered."""
SECTIONS = {
    "medications": ("Medications","Medication name",{"strength":"Strength","form":"Formulation","dose":"Prescribed dose","route":"Route","frequency":"Frequency","sig":"Full prescription instructions","indication":"Indication","prescriber":"Prescriber","pharmacy":"Pharmacy","status":"Medication status","hold":"Hold date and reason","ndc":"Package NDC","timing":"When to take"}),
    "conditions": ("Conditions","Condition name",{"status":"Condition status","onset":"Onset","provider":"Managing provider","notes":"Notes"}),
    "allergies": ("Allergies and intolerances","Substance",{"classification":"Classification","reaction":"Reaction","severity":"Severity","status":"Allergy status","notes":"Notes"}),
    "precautions": ("Critical precautions","Precaution",{"details":"Details"}),
    "history": ("Medical and surgical history","Event or procedure",{"when_recorded":"Event date","provider":"Provider","details":"Details"}),
    "devices": ("Devices and implants","Device",{"model":"Model","placed":"Placement date","details":"Details"}),
    "accessibility": ("Accessibility and communication","Need or accommodation",{"details":"Details"}),
    "providers": ("Care providers","Provider name",{"specialty":"Specialty","phone":"Phone","address":"Address","notes":"Profile notes"}),
    "pharmacies": ("Pharmacies","Pharmacy name",{"phone":"Phone","address":"Address","notes":"Profile notes"}),
    "hospitals": ("Preferred hospitals","Hospital name",{"phone":"Phone","address":"Address","notes":"Profile notes"}),
    "contacts": ("Emergency contacts","Contact name",{"relationship":"Relationship","phone":"Phone","alternate":"Alternate phone"}),
    "insurance": ("Insurance","Carrier",{"plan":"Plan","member_number":"Member ID","group_number":"Group number","phone":"Phone"}),
    "directives": ("Advance directives and proxies","Directive",{"proxy":"Healthcare proxy","phone":"Proxy phone","location":"Document location","details":"Details"}),
    "notes": ("Additional notes","Title",{"details":"Note"}),
}
OPTIONS={
    "Medication status":["Unknown","Active","On hold","Discontinued"],
    "Condition status":["Unknown","Active","Resolved","Historical","Suspected"],
    "Classification":["Unknown","Allergy","Intolerance","Adverse reaction"],
    "Severity":["Unknown","Mild","Moderate","Severe"],
    "Allergy status":["Unknown","Confirmed","Suspected","Ruled out"],
}
