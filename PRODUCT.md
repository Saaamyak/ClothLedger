# Product

<!-- impeccable:product-schema 1 -->

## Platform

ios

## Stack

Native Swift, SwiftUI + SwiftData, iOS 17+, zero third-party dependencies.

## Users

A single person keeping a private laundry ledger. They log batches both at the door (laundry person waiting, one hand busy with the bag) and later, relaxed, from memory or a photo.

## Product Purpose

Track every laundry batch handed out: what went, what came back, what it cost, whether it is paid. Success = logging a bag in seconds and never losing a garment unnoticed.

## Operating Context

- Drop-off: count garments by type from ~43 presets in four tabs (Everyday, Ethnic, Home, Winter & Formal) plus custom items, optional photos, amount in ₹. Full list in ARCHITECTURE.md.
- Return: usually everything comes back, so one tap ("Mark All Returned") is the default path; per-item counting only when something is off.
- A shortfall turns the batch into a Discrepancy with the exact missing count shown.

## Capabilities and Constraints

- Statuses: In Wash, Returned, Discrepancy. Paid / Unpaid flag. Currency ₹ INR.
- Photos via camera and photo library, stored compressed (JPEG 0.7).
- Local only, single user, no sync or sharing.
- Local reminder notifications per batch at a user-chosen date and time: return due, overdue nudges (up to 3), unpaid payment, missing items.

## Brand Commitments

User-pinned "Dark Academia" ledger theme: espresso #14110F, mahogany #1E1916, walnut #28221E, parchment #EAE0D5, sepia #A69888, antique brass #C6A15B (sole tint), forest sage #3D5A45, oxblood #8C2D2D, 1pt brass hairlines at 25%. Serif (New York) for titles, monospaced digits for numbers, 12pt radii, uppercase tracked status pills, dark mode forced.

## Product Principles

1. Speed at the door beats completeness: every logging action is one tap.
2. The happy path is one tap; detail appears only when something is wrong.
3. Numbers are the truth: counts, dates and ₹ always aligned and legible.
4. Simple over clever: few screens, no settings.
