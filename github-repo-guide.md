# GitHub Repository Guide - Kubernetes January 2026 Cohort

## Overview

Every student in this cohort should maintain two GitHub repositories: one private for classwork and one public for polished, portfolio-ready work. This guide explains how to set them up, what goes where, and how to give your TAs access.

---

## The Two-Repo System

### 1. Private Repository (for classwork)

Suggested name: `k8s-cohort-private` or `kubernetes-classwork`

This is your working space. Push everything here freely. Assignments, rough labs, notes, broken YAML, attempts that failed. This is where you learn. It is not meant for hiring managers.

What goes here:
- Weekly assignments
- Lab attempts (including failed ones)
- Class notes and rough configs
- Anything you are still figuring out

### 2. Public Repository (for your portfolio)

Suggested name: `kubernetes-portfolio`

This is your professional face. Only push polished, well-documented, working work here. A hiring manager who opens this repo should be impressed, not confused.

What goes here:
- Completed projects with clean READMEs
- Working Kubernetes manifests with comments
- Capstone and phase project work
- Anything you would be proud to show in an interview

The rule of thumb: if you would not be comfortable with a hiring manager reading it on a Monday morning, it goes in the private repo.

---

## Example: A Day in the Life of Alex Obi

Alex is a student in the cohort working through Week 3 on Deployments and Services.

In her **private repo** she pushes freely:

```
week3-assignment1.yaml        # basic deployment, fixed typos as she went
notes.md                      # rough notes from class
week3-lab-attempt1.yaml       # first attempt, broken
week3-lab-attempt2.yaml       # fixed version after debugging
```

In her **public repo** she only pushes polished work:

```
deployments/nginx-blue-green.yaml    # clean, working, fully commented
README.md                            # explains what it does and how to run it
```

---

## What a Good Public README Looks Like

Here is an example based on Alex's public portfolio repo:

```markdown
# Kubernetes Portfolio - Alex Obi

A collection of production-grade Kubernetes configurations built during hands-on training.

## Projects

### Blue-Green Deployment with NGINX
Demonstrates zero-downtime deployments using two live environments.
- Tools: Kubernetes, kubectl, NGINX
- Concepts: Deployments, Services, Labels, Selectors
- File: deployments/nginx-blue-green.yaml

How to run:
  kubectl apply -f deployments/nginx-blue-green.yaml
  kubectl get svc nginx-service

### Coming soon
- Persistent Volumes and StatefulSets
- Helm chart deployments
- CI/CD with GitHub Actions
```

Keep your README updated as you add projects. It is the first thing a recruiter sees.

---

## How to Add Your Collaborators to Your Private Repo

Your TAs and instructor need access to your private repo so they can review your assignments and give feedback. Follow these steps:

### Step 1 - Go to your private repo settings

On GitHub, open your private repo and click **Settings** at the top.

### Step 2 - Open Collaborators

In the left sidebar, click **Collaborators** (under Access).

### Step 3 - Add each person

Click **Add people** and search for each person by their GitHub username. Set their role to **Write** so they can leave comments and review your work.

Add all of the following:

| Name | GitHub Username |
|------|----------------|
| Olu Alade (Instructor) | `muyisbox` |
| Bode Pillar | `bodepillar` |
| Dare Oke | `damoke012` |
| Abiola | `labiolly37` |
| Idris Fagbemi | `stwins60` |
| Babajide Ajisafe | `bojide` |
| David Asamoah | `daveasam141` |

### Step 4 - They accept the invite

Each person will receive an email invite to your repo. Once they accept, they will have access to review your work.

---

## Submitting Assignments

When you complete an assignment:

1. Push your work to your **private repo**
2. DM the assigned TA on Slack with a link to the specific file or folder
3. Do not submit assignments as pull requests to the cohort repo

Your TA will review your work and reply in Slack with feedback.

---

## Quick Reference

| What | Where |
|------|-------|
| Assignments | Private repo |
| Lab attempts (rough) | Private repo |
| Class notes | Private repo |
| Polished projects | Public repo |
| Portfolio pieces | Public repo |
| Capstone work | Public repo |

---

*Questions? Drop a message in `#kubernetes-january-2026-cohort` or reach out to any TA directly.*
