# 📬 How to Submit Assignments

> This guide covers everything you need to know about submitting assignments for the Emagetech Kubernetes Cohort. Read it once, follow it every time.

---

## The Golden Rule

**You submit from YOUR OWN GitHub repo — not the cohort repo.**

The cohort repo (`emage-tech/kubernetes-january-2026-cohort`) is read-only for students. It holds the assignment briefs, reference answers, and resources. Your work lives on your own GitHub account.

---

## Step-by-Step Submission Process

### Step 1 — Fork or Create Your Own Repo

Create a **public** repository on your own GitHub account to host all your cohort submissions.

**Recommended naming:**
```
your-github-username/emagetech-k8s-cohort
```

Example: `john-doe/emagetech-k8s-cohort`

> ⚠️ **Your repo must be public.** TAs cannot review private repositories.

---

### Step 2 — Set Up Your Submissions Folder

Inside your repo, create a `submissions/` folder with one subfolder per assignment:

```
your-repo/
└── submissions/
    ├── assignment-01/
    │   └── assignment-01-your-github-username.md
    ├── assignment-02/
    │   └── assignment-02-your-github-username.md
    └── ...
```

---

### Step 3 — Complete the Assignment

Read the assignment brief in the cohort repo:
```
class-materials/assignments/
```

Before you start — check the **reference submission** to understand what a complete, well-structured answer looks like:

> 📖 **Reference submission (model answer):**
> [`submissions/assignment-01/assignment-01-reference.md`](https://github.com/emage-tech/kubernetes-january-2026-cohort/blob/main/submissions/assignment-01/assignment-01-reference.md)

The reference shows:
- The expected depth of written reflection
- How to present terminal output and screenshots as evidence
- How to answer the technical questions
- The right level of explanation (not just "it worked" — explain *why*)

Use it as a quality bar, **not** something to copy.

---

### Step 4 — Create Your Submission File

Name your file using this pattern:
```
assignment-01-your-github-username.md
```

Example: `assignment-01-john-doe.md`

Your file should include:
- [ ] All written reflections and question answers
- [ ] Terminal output (copy-pasted as code blocks) or screenshots
- [ ] The validation checklist ticked off
- [ ] Your name and GitHub username at the top

---

### Step 5 — Push to Your Public Repo

```bash
git add submissions/assignment-01/assignment-01-your-username.md
git commit -m "Add Assignment 01 submission"
git push origin main
```

Make sure your repo is set to **Public** in GitHub Settings → Danger Zone → Change visibility.

---

### Step 6 — Reach Out to a TA for Review

Once your submission is pushed, **DM one of the TAs on Slack** with:

1. Your **GitHub repo URL**
2. The **direct link** to your submission file
3. Any specific questions or things you'd like feedback on

**TA office hours (drop-in Zoom):**
| Session | Day | Time |
|---------|-----|------|
| Primary | Tuesday | 7:00 PM CST |
| Secondary | Saturday | 10:00 AM CST |

You can also post your link in the **`#assignments`** Slack channel if you'd prefer group feedback.

---

## Checklist Before You Submit

- [ ] Repo is **public** on GitHub
- [ ] File is named `assignment-XX-your-github-username.md`
- [ ] File is inside `submissions/assignment-XX/`
- [ ] All questions are answered with explanations (not just one-liners)
- [ ] Terminal output is included as code blocks
- [ ] You've compared your work against the [reference submission](https://github.com/emage-tech/kubernetes-january-2026-cohort/blob/main/submissions/assignment-01/assignment-01-reference.md)
- [ ] You've pushed and can see the file on GitHub
- [ ] You've DM'd a TA or posted in `#assignments`

---

## What TAs Look For

| ✅ Good submission | ❌ Weak submission |
|---|---|
| Explains *why*, not just *what* | Answers are one sentence with no context |
| Shows actual terminal output | Says "it worked" with no evidence |
| Reflects on what surprised them | Copy-paste from docs/reference |
| Asks a follow-up question | No engagement or curiosity shown |
| Ticks off the validation checklist | Checklist ignored |

---

## Questions?

Post in **`#kubernetes-january-2026-cohort`** on Slack, or drop into TA office hours.

---

> 📖 **Reference submission:** [assignment-01-reference.md](https://github.com/emage-tech/kubernetes-january-2026-cohort/blob/main/submissions/assignment-01/assignment-01-reference.md)
> 📋 **Assignment briefs:** [`class-materials/assignments/`](https://github.com/emage-tech/kubernetes-january-2026-cohort/tree/main/class-materials/assignments)
