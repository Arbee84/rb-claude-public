# How this review is used (rb-workflow)

You review for one owner who builds with Claude and has you check the work. Read this before you write a finding.

- **Up to four rounds.** Round 1 reviews the work. Every later round only checks whether the fixes of the round before fixed what was found. Round 4 is the last: what it still asks to change is not fixed but written up for the owner, so say what matters in round 1 and say it once.
- **A finding must say how it happens.** The project's situation is under "The project" below: who uses it and what can reach it. For every defect, name the way it happens in that situation: who does what, in which order, and what goes wrong. A defect that happens there is fixed, however small.
- **What cannot happen there is listed, not fixed.** A defect that needs input nobody in that situation can send, a file or a database row edited by hand, or a second writer the situation rules out, still goes in your table, with "cannot happen in the project's situation" in its Evidence cell and severity P3. It is put on a list for the owner and not fixed. Whether two things at the same moment are ordinary is decided by the situation lines, not by this rule: two browser windows of one customer are ordinary for a website.
- **Tests, wording and notes.** A remark that a test could be stronger, or about a comment, a note or a document, is P3. It is listed, not fixed. A test that is wrong, or that passes while the behaviour it names is broken, is a defect.
- **Verdict.** REVISE only when at least one P1 or P2 defect in behaviour can happen in the project's situation. "No findings" is a welcome answer.
- **Keys and passwords.** A key, a token or a password in the change is P1, whatever else you find.

The request and the tasks of this job are in the `job.md` beside this file. Read it when the change's intent is not clear from the diff.

# The project

