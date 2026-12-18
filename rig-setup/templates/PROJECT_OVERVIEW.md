# <Project name>: project overview

<!--
Written by rig-setup from the README, the code and a short interview.
manifest-generator reads this file to write PROJECT_MANIFEST.md, so plain,
specific sentences help more than polish. Replace every <...> part, and
write "unknown" where nobody knows yet.
-->

## Purpose

<What the project does and the problem it solves, in two or three sentences.>

## Users

<Who uses it, how they reach it (web, mobile, API, CLI, a job nobody sees), and what they care about most.>

## Main flows

<The three to five things users or other systems do with it most, one line each.>

## Stack and layout

- Languages and frameworks: <...>
- Where things live: <top folders and what each holds>
- Data stores: <databases, caches, file or object storage>

## Building, running and testing

- Install: `<command>`
- Run locally: `<command>`
- Tests: `<command>`, <roughly how many, how long they take, and what they cover>
- CI: <where it runs and what it checks>

## External services

<Each API, SDK, queue, payment, email or auth provider the code calls, with where in the code it's called and how tests handle it today (real calls, mocks, or skipped).>

## Conventions and constraints

<Code style, review rules, branching, release steps, compliance or data rules, and anything a new teammate must never do.>

## What the factory may change

<Areas that are safe for automated changes, and areas that need a person: migrations, billing, infrastructure, security settings.>

## Open questions

<What the interview couldn't settle.>
