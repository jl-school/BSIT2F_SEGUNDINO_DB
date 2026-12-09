-- =====================================================================
-- 03_operations.sql  -  SELECT / UPDATE / DELETE / JOIN / WHERE / ORDER BY /
--                       aggregates / GROUP BY demonstrations
-- (In Letos, highlight ONE statement at a time and press F9 / Execute.)
-- =====================================================================
PRAGMA foreign_keys = ON;

-- ---------------------------------------------------------------------
-- A. SELECT
-- ---------------------------------------------------------------------
-- A1. All users with automatically calculated age
SELECT user_id, username, full_name, account_type, account_status, age FROM v_users_with_age;

-- A2. Billing statement layout (as required in the spec)
SELECT * FROM v_billing_statement;

-- A3. Savings transactions list (No., unique random transaction ID, category, status)
SELECT * FROM v_all_savings_transactions;

-- ---------------------------------------------------------------------
-- B. JOIN
-- ---------------------------------------------------------------------
-- B1. Loan applications with borrower, bank and reviewing admin (INNER + LEFT JOIN)
SELECT l.loan_id, u.full_name, b.bank_name, b.bank_account_no, l.loan_amount, l.received_amount,
       l.repayment_months, l.status, a.full_name AS reviewed_by
FROM loan_applications l
JOIN users u        ON u.user_id = l.user_id
JOIN bank_details b ON b.user_id = u.user_id
LEFT JOIN administrators a ON a.admin_id = l.reviewed_by;

-- B2. Registration documents with their verification state
SELECT u.full_name, d.document_type, d.verification_status, d.remarks
FROM submitted_documents d
JOIN registration_applications r ON r.application_id = d.application_id
JOIN users u ON u.user_id = r.user_id;

-- B3. Payments made against each bill
SELECT u.full_name, b.installment_no, b.due_date, b.total_due, p.amount_paid, p.payment_date, p.reference_no
FROM loan_payments p
JOIN billing_statements b ON b.billing_id = p.billing_id
JOIN users u ON u.user_id = b.user_id;

-- ---------------------------------------------------------------------
-- C. WHERE and ORDER BY
-- ---------------------------------------------------------------------
-- C1. Active Premium users, oldest first
SELECT full_name, birthday, age FROM v_users_with_age
WHERE account_type = 'Premium' AND account_status = 'Active'
ORDER BY birthday ASC;

-- C2. Completed deposits only, biggest first (user filters "deposit only")
SELECT "No.", transaction_id, full_name, amount, requested_at FROM v_all_savings_transactions
WHERE category = 'Deposit' AND status = 'Completed' ORDER BY amount DESC, requested_at DESC;

-- C3. Search a savings transaction by ID
SELECT * FROM v_all_savings_transactions WHERE transaction_id = 'MB-2025-2';

-- C4. Pending loan requests waiting for admin action
SELECT loan_id, user_id, loan_amount, repayment_months, applied_at
FROM loan_applications WHERE status = 'Pending' ORDER BY applied_at;

-- C5. Current month's bills (empty result => show "No bills to pay")
SELECT * FROM v_current_billing;

-- C6. Billing history for one user, grouped visually by Year -> Month
SELECT bill_year, bill_month, installment_no, due_date, total_due, status
FROM v_billing_history WHERE user_id = 1 ORDER BY bill_year DESC, bill_month DESC;

-- ---------------------------------------------------------------------
-- D. AGGREGATE FUNCTIONS and GROUP BY
-- ---------------------------------------------------------------------
-- D1. Total loans per user (COUNT, SUM, AVG, MIN, MAX)
SELECT u.full_name, COUNT(l.loan_id) AS total_loans, SUM(l.loan_amount) AS total_borrowed,
       AVG(l.loan_amount) AS avg_loan, MIN(l.loan_amount) AS smallest, MAX(l.loan_amount) AS largest
FROM users u JOIN loan_applications l ON l.user_id = u.user_id
GROUP BY u.user_id, u.full_name ORDER BY total_borrowed DESC;

-- D2. Loans by status
SELECT status, COUNT(*) AS loans, SUM(loan_amount) AS total_amount FROM loan_applications GROUP BY status;

-- D3. Savings transactions per category and status
SELECT category, status, COUNT(*) AS transactions, SUM(amount) AS total_amount
FROM savings_transactions GROUP BY category, status ORDER BY category, status;

-- D4. Total savings transactions per user
SELECT u.full_name, COUNT(*) AS txn_count, SUM(st.amount) AS total_amount
FROM savings_transactions st
JOIN savings_accounts s ON s.savings_id = st.savings_id
JOIN users u ON u.user_id = s.user_id
GROUP BY u.user_id, u.full_name;

-- D5. Members per account type; only types with 1+ members (HAVING)
SELECT t.type_name, COUNT(*) AS members FROM users u JOIN account_types t USING (account_type_id)
GROUP BY t.type_name HAVING COUNT(*) >= 1;

-- D6. Total savings held, and total amount billed vs collected
SELECT SUM(balance) AS total_savings_held FROM savings_accounts;
SELECT SUM(total_due) AS billed, SUM(CASE WHEN status = 'Completed' THEN total_due ELSE 0 END) AS collected
FROM billing_statements;

-- D7. Admin-only company earnings section
SELECT * FROM v_company_earnings;

-- D8. Loans / Savings / Billing per user (admin user-details page)
SELECT * FROM v_user_summary;

-- ---------------------------------------------------------------------
-- E. UPDATE
-- ---------------------------------------------------------------------
-- E1. Admin changes a user's account status (re-enable Maria after she settles her overdue bill)
INSERT INTO loan_payments (billing_id, amount_paid, payment_date, reference_no)
SELECT billing_id, total_due, datetime('now'), 'PAY-0003' FROM billing_statements WHERE loan_id = 2;   -- bill + 2% penalty, marks bill Completed + loan Settled
UPDATE users SET account_status = 'Active', disabled_reason = NULL WHERE user_id = 2;

-- E2. User manages personal details (account type is NOT editable by the user)
UPDATE users SET address = '99 New Address St, Makati City', contact_number = '09991234567' WHERE user_id = 2;

-- E3. Admin changes an account type (the trigger enforces the 50-member Premium cap)
UPDATE users SET account_type_id = 2 WHERE user_id = 5 AND account_status = 'Disabled';  -- (user 5 is still pending)

-- E4. Admin approves a loan (trigger logs it and notifies the borrower)
UPDATE loan_applications SET status = 'Approved', reviewed_by = 1, reviewed_at = datetime('now'),
       released_at = datetime('now') WHERE loan_id = 3;      -- generates 6 monthly bills

-- E5. Loan limit +5,000 and term +3 months after a perfect repayment cycle (auto-recorded in loan_transactions)
UPDATE users SET loan_limit = 15000, max_term_months = 15 WHERE user_id = 1;
SELECT * FROM loan_transactions WHERE user_id = 1 ORDER BY txn_no;

-- E6. Pending savings withdrawal request approved by admin
INSERT INTO savings_transactions (savings_id, category, amount) VALUES (2, 'Withdrawal', 1000);
UPDATE savings_transactions SET status = 'Completed', processed_by = 1, processed_at = datetime('now')
WHERE savings_id = 2 AND category = 'Withdrawal' AND status = 'Pending';

-- E7. Downgrade Premium users whose savings stayed at 0 for 3 months (no CRON needed:
--     run on login / admin page load)
UPDATE users SET account_type_id = (SELECT account_type_id FROM account_types WHERE type_name = 'Basic')
WHERE user_id IN (SELECT user_id FROM v_premium_zero_savings);

-- E8. Block an email address
INSERT INTO blocked_emails (email, reason, blocked_by) VALUES ('scammer@example.com', 'Repeated failed verification', 1);

-- ---------------------------------------------------------------------
-- F. DELETE (only where business rules allow)
-- ---------------------------------------------------------------------
-- F1. Rejected registrations are deleted automatically after 30 days (child rows cascade)
DELETE FROM users WHERE user_id IN (
    SELECT user_id FROM registration_applications WHERE status = 'Rejected' AND delete_after <= date('now'));

-- F2. Unblock an email address
DELETE FROM blocked_emails WHERE email = 'scammer@example.com';

-- F3. Remove failed savings transactions older than 1 year (completed ones are NEVER deleted)
DELETE FROM savings_transactions WHERE status = 'Failed' AND requested_at < datetime('now','-1 year');

-- ---------------------------------------------------------------------
-- G. CONSTRAINT TESTS  (each of these should FAIL with an error message)
-- ---------------------------------------------------------------------
-- INSERT INTO loan_applications (user_id, loan_amount, interest_amount, received_amount, repayment_months) VALUES (1, 1500, 45, 1455, 3);   -- not by thousands / below 5k
-- INSERT INTO savings_transactions (savings_id, category, amount, status) VALUES (1, 'Deposit', 50, 'Completed');                        -- below 100 minimum
-- INSERT INTO savings_transactions (savings_id, category, amount) VALUES (1, 'Withdrawal', 6000);                                         -- above 5,000
-- INSERT INTO users (username, password_hash, account_type_id, full_name, address, birthday, email, contact_number, tin_number)
--   VALUES ('abc', 'x', 1, 'Short Name', 'addr', '1990-01-01', 'a@b.com', '09171234567', '111-222-333');                                -- username < 6 chars
-- INSERT INTO users (username, password_hash, account_type_id, full_name, address, birthday, email, contact_number, tin_number)
--   VALUES ('blocked1', '$2y$10$abcdefghijklmnopqrstuuABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789ab', 1, 'Blocked Person', 'addr', '1990-01-01',
--           'fraudster@mailinator.com', '09171234568', '111-222-334');                                                                   -- blocked email
