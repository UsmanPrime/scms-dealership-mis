"""Builds 01_ERD/ERD.drawio from docs/design/conceptual_model.md.

Every entity, diamond and specialization circle has explicit centre
coordinates below, following docs/design/erd_layout_plan.md. Attribute
ellipses are stacked by chen.Chen.fan on the side named in each spec.

Usage: python erd_layout.py
"""
import os

import chen
import crowsfoot
import drawio as d
import model as mdl

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(os.path.dirname(os.path.dirname(HERE)), "01_ERD", "ERD.drawio")

A3 = (1587, 1123)
A2 = (2245, 1587)
A1 = (3179, 2245)


def page2(m):
    c = chen.Chen(m, 2, "Detailed Conceptual ERD: Organisation and Security", *A2)
    c.ent("Branch", 850, 230)
    c.ent("Employee", 850, 820)
    c.ent("SalesConsultant", 850, 1220)
    c.ent("AppUser", 1410, 820)
    c.ent("Role", 1970, 820)
    c.ent("Permission", 1970, 1300)
    c.ent("ConsultantStatusHistory", 330, 1420)
    c.attrs("Branch", [("L", 5), ("R", 5)])
    c.attrs("Employee", [("L", 12, None, 100)])
    c.attrs("SalesConsultant", [("R", 9, 150, 60)])
    c.attrs("AppUser", [("T", 5, 100), ("B", 5, 90)])
    c.attrs("Role", [("R", 4)])
    c.attrs("Permission", [("R", 5)])
    c.attrs("ConsultantStatusHistory", [("B", 5)])
    c.rel("R01", 780, 500)
    c.rel("R02", 960, 500)
    c.rel("R03", 1130, 820)
    c.rel("R04", 1690, 820)
    c.rel("R05", 1970, 1060, attr_side="L")
    c.isa("Employee", ["SalesConsultant"], 850, 1020, "d", False)
    c.rel("R07", 850, 1420)
    return c.finish()


def page3(m):
    c = chen.Chen(m, 3, "Detailed Conceptual ERD: Sales and CRM", *A1)
    c.ent("Customer", 650, 480)
    c.ent("Inquiry", 650, 1400)
    c.ent("InquiryStatusHistory", 650, 2050)
    c.ent("TradeInValuation", 1700, 480)
    c.ent("Booking", 2650, 1300)
    c.ent("Delivery", 2750, 700)
    c.ent("TestDrive", 1250, 1600)
    c.ent("ConsultantAssignment", 1350, 1950)
    c.ent("Variant", 1050, 760, border=True)
    c.ent("Employee", 2220, 770, border=True)
    c.ent("Vehicle", 1850, 1350, border=True)
    c.ent("SalesConsultant", 1900, 1950, border=True)
    c.ent("Branch", 2650, 2000, border=True)
    c.attrs("Customer", [("L", 11)])
    c.attrs("Inquiry", [("L", 18, None, 20)])
    c.attrs("InquiryStatusHistory", [("L", 4)])
    c.attrs("TradeInValuation", [("T", 12)])
    c.attrs("Booking", [("R", 19)])
    c.attrs("Delivery", [("T", 7, 100, -120)])
    c.attrs("TestDrive", [("L", 10)])
    c.attrs("ConsultantAssignment", [("B", 6, 75)])
    c.rel("R09", 650, 940)
    c.rel("R12", 650, 1725)
    c.rel("R11", 850, 1080)
    c.rel("R23", 1350, 580, a_side="L")
    c.rel("R20", 1175, 480)
    c.rel("R21", 1175, 940, a_side="B")
    c.rel("R22", 1960, 480)
    c.rel("R31", 2485, 735)
    c.rel("R30", 2700, 1000)
    c.rel("R29", 2175, 890)
    c.rel("R24", 1775, 915)
    c.rel("R25", 1500, 1100)
    c.rel("R26", 2250, 1325)
    c.rel("R17", 1250, 1300, b_side="T")
    c.rel("R18", 1550, 1475, b_side="L")
    c.rel("R14", 1050, 1950)
    c.rel("R15", 1610, 1950)
    c.rel("R19", 1575, 1775)
    c.rel("R27", 2275, 1625)
    c.rel("R28", 2650, 1650)
    c.rel("R10", 1000, 2190)
    c.key("Variant", "R")
    c.key("Employee", "T")
    c.key("Vehicle", "B")
    c.key("Branch", "B")
    return c.finish()


A0 = (4494, 3179)


def page4(m):
    c = chen.Chen(m, 4, "Detailed Conceptual ERD: Vehicles and Inventory", *A0)
    E = c.ent
    E("Branch", 2250, 1700, border=True)
    E("Vehicle", 1300, 1700)
    E("Variant", 1300, 700)
    E("VehicleModel", 500, 700)
    E("Make", 500, 1300)
    E("VehicleStatusHistory", 1750, 1150)
    E("SystemAlert", 2250, 700)
    E("Inquiry", 1750, 200, border=True)
    E("ServiceJob", 2950, 250, border=True)
    E("StockMovement", 3250, 1000)
    E("Invoice", 4100, 1000, border=True)
    E("InventoryItem", 3350, 1700)
    E("Part", 3650, 2850)
    E("Accessory", 4150, 2800)
    E("Supplier", 3030, 2850)
    E("ProcurementOrder", 2500, 2620)
    E("ProcurementOrderLine", 2500, 2990)
    E("VehicleTransfer", 1850, 2450)
    E("Booking", 1850, 3050, border=True)
    E("UsedVehicleDetail", 1150, 2600)
    E("Employee", 1150, 3050, border=True)
    c.rel("R35", 1775, 1700)
    c.rel("R34", 1300, 1200)
    c.rel("R33", 900, 700)
    c.rel("R32", 500, 1000)
    c.rel("R38", 1525, 1425)
    c.rel("R39", 2000, 1425)
    c.rel("R54", 2250, 1200)
    c.rel("R56", 1775, 700)
    c.rel("R58", 2000, 450)
    c.rel("R57", 2600, 475)
    c.rel("R50", 3100, 625)
    c.rel("R48", 2700, 1300)
    c.rel("R49", 2850, 1480)
    c.rel("R52", 3675, 1000)
    c.rel("R46", 2800, 1700)
    c.rel("R47", 3300, 1425)
    c.rel("R55", 2950, 850)
    c.isa("InventoryItem", ["Part", "Accessory"], 3850, 2450, "d", True)
    c.rel("R60", 3150, 2350)
    c.rel("R62", 2760, 2750)
    c.rel("R63", 2390, 2150)
    c.rel("R51", 2980, 2150, b_side="T")
    c.rel("R65", 2500, 2805)
    c.rel("R67", 1450, 3030)
    c.rel("R66", 3350, 2960)
    c.rel("R41", 1575, 2075)
    c.rel("R42", 1900, 1950)
    c.rel("R43", 2100, 2100)
    c.rel("R44", 1850, 2750)
    c.isa("Vehicle", ["UsedVehicleDetail"], 1150, 2150, "d", False)
    c.rel("R37", 1150, 2825)
    c.rel("R68", 2250, 2330, b_side="T")
    c.rel("R61", 3030, 3135, a_side="B", a_points=[(1290, 3135)])
    plan = [("Vehicle", "L"), ("Variant", "T"), ("InventoryItem", "R"), ("Supplier", "R"),
            ("VehicleTransfer", "LRB"), ("StockMovement", "LRTB"),
            ("SystemAlert", "LRTB"), ("UsedVehicleDetail", "LR"), ("VehicleModel", "LT"), ("Make", "LB"),
            ("VehicleStatusHistory", "LRT"), ("Part", "TR"), ("Accessory", "BR"), ("ProcurementOrderLine", "B")]
    po = c.ents["ProcurementOrder"]
    c.fan(po, "L", chen.items_for(m, "ProcurementOrder"), None, 120)
    for e, sides in plan:
        c.auto(e, sides=sides)
    stocks = next(s for s in c.page.shapes if s.id == "rel_R46")
    c.fan(stocks, "B", chen.rel_items(m.rel("R46")), None, -100)
    for b in ("Employee", "Branch", "Booking", "Inquiry", "ServiceJob", "Invoice"):
        c.key(b)
    for ch in c.choices:
        if ch[2] > 1000:
            print("    bad", ch)
    return c.finish()


def page5(m):
    c = chen.Chen(m, 5, "Detailed Conceptual ERD: Workshop", *A1)
    E = c.ent
    E("ServiceJob", 1300, 1150)
    E("Workshop", 1300, 450)
    E("ServiceBay", 1300, 1850)
    E("Branch", 500, 450, border=True)
    E("Employee", 1900, 450, border=True)
    E("CustomerVehicle", 2150, 1150)
    E("Customer", 2750, 1150, border=True)
    E("Vehicle", 2750, 1550, border=True)
    E("Variant", 2750, 1950, border=True)
    E("Inquiry", 2000, 1900, border=True)
    E("Part", 2100, 2100, border=True)
    c.rel("R76", 1300, 800)
    c.rel("R77", 1300, 1500)
    c.rel("R71", 330, 1150)
    c.rel("R69", 900, 450)
    c.rel("R70", 1600, 450)
    c.rel("R79", 1650, 800)
    c.rel("R75", 1725, 1150)
    c.rel("R72", 2450, 1150)
    c.rel("R73", 2450, 1350)
    c.rel("R74", 2400, 1650)
    c.rel("R78", 1650, 1525)
    c.rel("R80", 2100, 1650, a_dist=75)
    c.fan(c.ents["ServiceJob"], "L", chen.items_for(m, "ServiceJob"))
    c.fan(c.ents["CustomerVehicle"], "T", chen.items_for(m, "CustomerVehicle"), 100, 0)
    for e, sides in (("Workshop", "T"), ("ServiceBay", "LB")):
        c.auto(e, sides=sides)
    uses = next(s for s in c.page.shapes if s.id == "rel_R80")
    c.auto("USES", items=chen.rel_items(m.rel("R80")), owner=uses, sides="LRB")
    for b in ("Branch", "Employee", "Customer", "Vehicle", "Variant", "Inquiry", "Part"):
        c.key(b)
    for ch in c.choices:
        if ch[2] > 1000:
            print("    bad", ch)
    return c.finish()


def page6(m):
    c = chen.Chen(m, 6, "Detailed Conceptual ERD: Finance, Approvals and Audit", *A0)
    E = c.ent
    E("AppUser", 2250, 2350, border=True)
    E("AuditLog", 1250, 2350)
    E("TransactionLog", 3250, 2350)
    for name, x in (("ConsultantStatusHistory", 650), ("InquiryStatusHistory", 1250), ("ConsultantAssignment", 1850),
                    ("VehicleStatusHistory", 2650), ("StockMovement", 3250), ("SystemAlert", 3850)):
        E(name, x, 3050, border=True)
    E("Invoice", 900, 1550)
    E("InvoiceLine", 300, 1550)
    E("Payment", 1650, 1550)
    E("FinancialTransaction", 1650, 950)
    E("BranchBudget", 2450, 1750)
    E("ApprovalRequest", 3100, 1450)
    E("ApprovalAction", 3950, 1850)
    E("ApprovalPolicy", 3950, 1150)
    E("Vehicle", 150, 2100, border=True)
    E("InventoryItem", 600, 2100, border=True)
    E("ServiceJob", 450, 450, border=True)
    E("Employee", 1650, 250, border=True)
    E("Booking", 2150, 1150, border=True)
    E("Branch", 2450, 250, border=True)
    E("VehicleTransfer", 3100, 250, border=True)
    E("ProcurementOrder", 3750, 250, border=True)
    E("Role", 4300, 650, border=True)
    E("EventOutbox", 4150, 2400)
    E("StatusTransition", 4150, 2850)
    c.rel("R85", 600, 1550)
    c.rel("R86", 225, 1825)
    c.rel("R87", 450, 1825)
    c.rel("R88", 1275, 1550)
    c.rel("R91", 1650, 1300)
    c.rel("R90", 2300, 1300, a_side="T", a_dist=60)
    c.rel("R81", 1250, 1350)
    c.rel("R82", 675, 1000)
    c.rel("R83", 2050, 120, a_side="T", a_tip="L", a_points=[(880, 120)])
    c.rel("R97", 1300, 620, a_side="T", b_side="T", a_tip="R", b_tip="B",
          roles=("reversal", "original"))
    c.rel("R96", 1650, 600)
    c.rel("R94", 1000, 640, a_side="T")
    c.rel("R92", 2050, 600)
    c.rel("R95", 2300, 640)
    c.rel("R93", 2900, 650)
    c.rel("R99", 2500, 1150, b_side="T")
    c.rel("R102", 2775, 850)
    c.rel("R106", 3100, 850)
    c.rel("R107", 3425, 850)
    c.rel("R103", 3525, 1300)
    c.rel("R104", 4300, 900)
    c.rel("R108", 3525, 1650)
    c.rel("R105", 2725, 1275)
    # record ownership
    c.rel("R110", 1750, 2350)
    c.rel("R111", 2750, 2350)
    c.rel("R84", 600, 1950, a_side="B")
    c.rel("R89", 1640, 1950, b_tip="B")
    c.rel("R98", 2150, 1900)
    c.rel("R100", 2450, 2050)
    c.rel("R101", 3150, 1950)
    c.rel("R109", 3500, 2150)
    c.rel("R64", 3750, 650, b_points=[(3750, 2050)])
    for rid, x in (("R08", 650), ("R13", 1250), ("R16", 1850), ("R40", 2650), ("R53", 3250), ("R59", 3850)):
        c.rel(rid, x, 2700)
    c.fan(c.ents["ApprovalRequest"], "L", chen.items_for(m, "ApprovalRequest"), None, 300)
    c.fan(c.ents["Invoice"], "B", chen.items_for(m, "Invoice"), None, 320)
    c.fan(c.ents["Payment"], "R", chen.items_for(m, "Payment"), None, 215)
    c.fan(c.ents["FinancialTransaction"], "L", chen.items_for(m, "FinancialTransaction"), None, 160)
    for e in ("BranchBudget", "AuditLog",
              "TransactionLog", "InvoiceLine", "ApprovalAction", "ApprovalPolicy", "EventOutbox", "StatusTransition"):
        c.auto(e)
    for b in ("AppUser", "ConsultantStatusHistory", "InquiryStatusHistory", "ConsultantAssignment",
              "VehicleStatusHistory", "StockMovement", "SystemAlert", "Vehicle", "InventoryItem", "Employee",
              "ServiceJob", "Booking", "Branch", "VehicleTransfer", "ProcurementOrder", "Role"):
        c.key(b)
    for ch in c.choices:
        if ch[2] > 1000:
            print("    bad", ch)
    return c.finish()


OWNERSHIP = {"R08", "R13", "R16", "R40", "R53", "R59", "R64", "R84", "R89", "R98", "R100", "R101", "R109",
             "R111", "R31", "R79"}


def overview_rels(m):
    core = set(m.core_entities())
    out = []
    for r in m.rels.values():
        if r.isa or r.rid in OWNERSHIP:
            continue
        if r.a in core and r.b in core:
            out.append(r.rid)
    return out


def page1(m):
    c = chen.Chen(m, 1, "Main Conceptual ERD", *A0)

    def E(name, x, y):
        c.ent(name, x, y, border=True)

    E("Branch", 250, 2050)
    E("Booking", 4100, 2050)
    E("Inquiry", 2400, 700)
    E("Customer", 2400, 250)
    E("Variant", 2400, 1250)
    E("Vehicle", 2400, 1800)
    E("AppUser", 900, 850)
    E("Role", 400, 1200)
    E("Employee", 900, 1300)
    E("ServiceJob", 1650, 1450)
    E("Workshop", 1350, 1000)
    E("ServiceBay", 1950, 1000)
    E("InventoryItem", 1050, 1850)
    E("Part", 1650, 1850)
    E("Accessory", 1350, 1650)
    E("SalesConsultant", 3300, 1250)
    E("TestDrive", 2900, 1050)
    E("ConsultantAssignment", 3300, 800)
    E("Delivery", 3700, 1500)
    E("VehicleTransfer", 1900, 2350)
    E("ApprovalRequest", 2400, 2650)
    E("Invoice", 2400, 3000)
    E("Payment", 1650, 2850)
    E("AuditLog", 1520, 850)
    pos = {
        "R09": (2400, 475), "R10": (250, 700, dict(a_side="L", a_tip="R", b_side="T", b_tip="B")),
        "R25": (4100, 700, dict(a_side="R", a_tip="L", b_side="T", b_tip="B")),
        "R11": (2400, 975), "R34": (2400, 1525), "R35": (1300, 2000), "R26": (3250, 1950),
        "R28": (3500, 2050), "R41": (2250, 1975), "R42": (1100, 2150), "R43": (1100, 2300),
        "R44": (3000, 2200), "R106": (2150, 2500), "R102": (1100, 2500), "R105": (3250, 2400),
        "R83": (1000, 2900), "R81": (3250, 2700), "R90": (2025, 2750), "R88": (2025, 2925),
        "R82": (725, 2440), "R04": (650, 1000), "R03": (900, 1075), "R01": (450, 1550),
        "R02": (600, 1650), "R70": (1150, 1100), "R69": (800, 1525), "R71": (1650, 1000),
        "R76": (1500, 1225), "R77": (1800, 1225), "R78": (2150, 1100), "R80": (1650, 1650),
        "R46": (650, 1950), "R17": (2650, 875), "R18": (2650, 1425), "R19": (3100, 1150),
        "R14": (2850, 750), "R15": (3300, 1025), "R27": (3700, 1650), "R30": (3900, 1775),
        "R110": (1210, 850),
    }
    rids = overview_rels(m)
    missing = [r for r in rids if r not in pos]
    if missing:
        raise ValueError(f"overview: no position for {missing}")
    for rid in rids:
        v = pos[rid]
        c.rel(rid, v[0], v[1], **(v[2] if len(v) > 2 else {}))
    c.isa("Employee", ["SalesConsultant"], 2700, 1300, "d", False)
    c.isa("InventoryItem", ["Part", "Accessory"], 1350, 1850, "d", True)
    for name in c.ents:
        c.key(name, "T" if name == "AuditLog" else None)
    c.note(40, 30, 1700, 115,
           "<b>Page 1 · Main Conceptual ERD</b><br>"
           "Core entities and selected relationships. Detailed conceptual ERDs are on pages 2 to 6. "
           "Logical ERDs are on pages 7 to 11, in the same subject order.<br>"
           "Rectangle = entity; diamond = relationship; oval = attribute; underline = key. "
           "Double rectangle/diamond = weak entity/identifying relationship; dashed underline = partial key.<br>"
           "Double oval = multivalued; dashed oval = derived. (min,max) counts links per entity; "
           "a double line means total participation. In a specialization, d = disjoint and o = overlapping.")
    c.note(40, A0[1] - 110, 1050, 70,
           "See page 3 for HANDS_OVER, page 5 for ADVISES and page 6 for other AppUser links. "
           "Both the detailed audit relationship and its SQL mapping appear on pages 6 and 11.")
    return c.finish()


PAGES = [page1, page2, page3, page4, page5, page6]


def build():
    m = mdl.load()
    pages = [f(m) for f in PAGES] + crowsfoot.logical_pages(m)
    d.save(OUT, pages)
    return OUT


if __name__ == "__main__":
    print(build())
