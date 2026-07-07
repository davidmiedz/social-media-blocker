# Real-Device QA Checklist

Family Controls and DeviceActivity behavior must be validated on a physical iPhone before App Store submission.

- Fresh install opens onboarding and does not show the debug overlay in Release.
- Screen Time permission approved path: app selection opens and saved apps/categories persist after app restart.
- Screen Time permission denied path: user sees a clear permission prompt and cannot start blocking.
- Start a subscribed focus session, background the app, lock the phone, then reopen and confirm the countdown reflects the stored end time.
- Kill and relaunch the app during an active session; selected apps/categories remain blocked and the app restores the running or proof-required state.
- Let the timer expire while the app is backgrounded; selected apps/categories remain blocked until proof is accepted.
- Submit invalid proof and confirm blocking remains active.
- Submit valid proof and confirm selected apps/categories unblock.
- Configure an automatic study block, wait for the DeviceActivity interval to start, and confirm selected apps/categories are shielded while the app is closed.
- Confirm automatic blocks end at the scheduled time.
- Purchase Focus Pro in sandbox/TestFlight and confirm sessions and schedules unlock.
- Restore an existing sandbox/TestFlight subscription from a fresh install.
- Test expired/cancelled sandbox entitlement and confirm paid features lock again.
- Confirm web domains are not shielded by manual or automatic blocks.
