# Architecture

<!-- Keep this current with every structural change; agents read it before planning. -->

## Overview

Flutter with SQLite on the phone, no server (D-014). The parts are designed with the first build steps ([`BUILD_PLAN.md`](BUILD_PLAN.md)). What is already fixed is below.

## Components

| Component | Responsibility | Depends on |
|---|---|---|

## Data storage

On the user's phone, with versioned migrations and a copy before each one. Shared data lies in the user's own Google Drive or Nextcloud, never on a server of the project (D-006).

## Boundaries

Calculating works fully without a network. Only the barcode lookup and the sharing use it. A barcode lookup sends the barcode, the app's name and version and a contact address of the project, but no user or device id.
