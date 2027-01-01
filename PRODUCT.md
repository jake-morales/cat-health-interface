# Product

<!-- impeccable:product-schema 1 -->

## Platform

ios

The phone is the primary surface and should feel native. The only client is a native SwiftUI iOS app (`frontend-ios/`). Android is not supported in the near future; if it comes, it will be a separate native client in its own folder. There is no web app.

## Users

Cat owners in general: anyone who signs up should be able to pick the app up and use it without help. They log their cats' habits during ordinary daily care, often right at the litter box or the food bowl, with the phone in one hand. Many households have more than one cat.

## Product Purpose

CHI (Cat Health Interface) lets owners log their cats' habits and turn the log into something useful. Success means:

- **Spotting changes early:** trends and anything abnormal are easy to notice before they become a problem.
- **Vet-ready records:** an accurate, dated history, with photos, that an owner can bring to an appointment.
- **A fast daily habit:** logging takes seconds, so it actually happens every day.
- **Multi-cat clarity:** several cats stay separate and can be compared.

## Positioning

Built specifically for cats, not as a generic pet or human health tracker. Scales, terms and records are chosen for cat care and the way cat owners observe their cats.

## Operating Context

- Logging happens in the moment, during care routines, so entry has to be quick and one-handed.
- Records are later reviewed for trends. At a vet visit, the owner hands over or shows the app on their own phone; there is no export or sharing feature.
- Owners switch between cats; the app tracks a selected cat.

## Capabilities and Constraints

- **Accounts:** email/password signup and login; each user sees only the cats they manage and those cats' records.
- **Shared cats:** a cat can have several parents with equal access, added by email invite.
- **Cats:** name, breed, age, birthday, and an optional profile photo with saved crop framing.
- **Poop logs:** timestamp plus a 1–7 hardness scale (1 Separate hard lumps, 2 Lumpy sausage, 3 Cracked sausage, 4 Smooth sausage, 5 Soft blobs, 6 Mushy, 7 Watery), optional notes, and up to 5 reference photos per log. The app shows a hardness breakdown.
- **Vomit logs:** timestamp, optional notes, and up to 5 reference photos per log. A month calendar separates days with a vomit, days an owner confirmed had none, and days not recorded; unrecorded days are never assumed to be vomit-free.
- **Medications:** typed in per cat with a name and a dosage in mg (the only unit for now), taken daily or every few days or weeks from a start date (such as every 2 weeks); a late dose doesn't move the schedule. Each dose has a timestamp, the amount given and optional notes. A medication can be stopped without losing its doses. A month calendar shows the days with doses, with a checklist of the selected day's medications that logs today's with one tap; days without a log are "not recorded", never "missed". No reminders.
- **Planned:** feeding logs and weight tracking.
- **Photos:** JPEG/PNG/GIF/WebP/HEIC up to 15 MB; metadata (including GPS) is stripped; files are served only to their authenticated owner.
- **Hosting:** a single self-hosted home server (FastAPI + PostgreSQL); production host `mychi.online`. No cloud object storage.
- **Vet sharing:** done by showing the app on the owner's phone, so history and photos must read clearly to someone else holding the device.
- **Undecided:** which readings, if any, the app flags as abnormal.

## Brand Commitments

- Name: **CHI**, named after the founder's cat, Chi, and standing for Cat Health Interface. Use "CHI" in the UI.
- No logo or brand assets yet. The iOS app has no custom icon yet.

## Evidence on Hand

None. There are no testimonials, users, vet endorsements, clinical sources, or usage data. Future work must not fabricate any of them, and must not make medical or diagnostic claims the product cannot support.

## Product Principles

1. **Seconds to log.** If an entry takes longer than the moment allows, it won't happen. Logging speed beats completeness.
2. **Make change visible.** A log is only valuable when deviations from a cat's own normal stand out.
3. **Records a vet can trust.** Accurate timestamps, clear scales, and photos over vague summaries.
4. **Every cat is its own record.** Never blur data between cats; always make it obvious which cat is selected.
5. **Inform, don't diagnose.** Surface patterns and leave medical judgment to the owner and their vet.
