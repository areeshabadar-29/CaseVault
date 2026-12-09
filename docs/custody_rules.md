# Custody rules (Member C)

1. **Who may collect evidence.** Only an officer with an active assignment on the case (`fn_has_active_assignment`), through `sp_add_evidence`. Evidence always belongs to one case.
2. **Who is the current holder.** `evidence.current_holder_id`. At collection the collector is the first holder.
3. **How a handover works.** `sp_transfer_evidence` runs in one transaction: the sender must be the current holder, the receiver must be Active, a row is added to `evidence_transfers`, `current_holder_id` is updated, and the action is audited. Each transfer starts with the officer who received the previous one, so the rows form an unbroken chain.
4. **Holder on leave.** The holder cannot hand over, so an SHO or senior command officer (`fn_is_sho_or_above`) authorizes the transfer. The SHO / SP is stored in `evidence_transfers.authorized_by`.
5. **Dispositions.** In Custody, In Lab (still open), then Sent to Court, Returned, Destroyed (finished). A case cannot be closed while any item is still In Custody or In Lab (`fn_case_has_open_evidence`).
6. **Nothing is deleted.** Evidence, transfers and statements use `ON DELETE NO ACTION` and an `INSTEAD OF DELETE` trigger that always refuses. Transfers and statements also refuse updates. Mistakes are fixed by a new row.
