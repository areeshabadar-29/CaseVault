# Court rules (Phase 8)

- `courts`: name (unique), type (Magistrate, Sessions, High Court) and city.
- `court_hearings`: a hearing of a case in a court, with a purpose (Remand, Bail, Final Report, Trial, Judgment, Other) and a status (Scheduled, Held, Adjourned, Cancelled).
- `sp_schedule_hearing`: the date cannot be in the past (50334). Only an SHO or senior command officer or an officer assigned to the case can schedule (50336).
- `sp_record_hearing_outcome`: a note is required. A hearing in the future cannot be Held or Adjourned yet (50344). Adjourned needs the next date, and a new Scheduled hearing is created that points back through `previous_hearing_id` (50339, 50345).
- A hearing with an outcome is final (50331, 50342). The case, court and date of a hearing cannot be edited (50332): adjourn it instead.
- `final_reports.court_id` and `custody_remands.court_id` (optional) record which court made the decision. The `magistrate` text column stays.
- `v_court_calendar` lists hearings with the days until each scheduled one.
