# Notes pour l’équipe de revue Apple

À coller dans *App Review Information > Notes* (4 000 octets maximum). Rédigé en anglais pour l’équipe de revue.
Aucun compte de démonstration n’est nécessaire : l’app n’a pas de connexion.

---

Garago (Garago) is a fully local app: no account, no login, no server, no ads, no third-party SDK.
All features can be reviewed immediately after launch. The app starts with an empty logbook.

IN-APP PURCHASE
One non-consumable: “Garago Pro” (com.manaprocess.garago.pro.lifetime).
The paywall never appears at launch. It opens only when a Pro feature is selected.

How to test the purchase:
1. Garage tab > “Add a vehicle” > choose a type, enter a name (e.g. “Scooter”) > Save > “Later”.
2. On the Garage screen, tap “Scan” (lock icon). The Pro screen opens with the localized price and “One-time purchase”.
3. Tap “Unlock Pro” and complete the purchase. Pro features unlock immediately.
4. Restore: Settings tab > “Restore purchases” (also available on the Pro screen).
Without Pro, the free tier remains fully usable: one active vehicle, unlimited manual logbook, reminders, documents, used-purchase checklists, backup and restore.

HOW TO TEST INVOICE SCANNING (Pro, on-device)
Scanning uses Apple’s Vision framework on the device. No image leaves the device.
1. Use any photo or PDF of an invoice. A fictitious sample invoice is attached to this submission [ATTACH docs/app-store/facture-fictive.png].
2. Garage > “Scan” > “Choose from Photos” (or “Choose from Files”, or “Take a photo”).
3. The app shows three steps (Document imported, Reading, Review), then a service form with the detected date, provider, total and odometer.
   Fields are marked “Detected” or “To check”. Nothing is saved until you tap “Save”.

HOW TO TEST THE RESALE PDF (Pro)
1. Add at least one service: Garage > “Add a service” > Save > “Done”.
2. Garage > scroll to “Vehicle file” > “Resale file”.
3. Choose what to include (private notes, license plate, serial number and receipts are off by default) > “Preview the PDF file”.
4. The share button in the preview opens the system share sheet.

PERMISSIONS
- Camera: requested only when the user chooses “Take a photo” (invoice, document or vehicle photo).
- Notifications: requested only when the user saves the first reminder that has a date. Reminders remain visible in the app if declined.
- Photos: the system photo picker is used; no photo library permission is requested.

DATA
The app collects no data. Backups, PDF files and CSV exports are created on the device and only leave it through the share sheet, at the user’s request.

Contact: [NAME, EMAIL, PHONE WITH + COUNTRY CODE]
