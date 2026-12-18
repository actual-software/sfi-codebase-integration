Add a local test harness that stands in for <the external services below>, so the project's tests run on one machine with no network access and no real credentials.

## Services to stand in for

<One line per service: its name, what the code calls (endpoints, SDK methods, queries or topics), and the files that call it.>

## What to build

- A fake or mock for each service above, answering from fixtures stored in the repository, with one success case and one failure case (an error response or a timeout) each.
- A switch that points the code at the fakes during tests, such as an environment variable or test configuration. Production code paths stay as they are.
- Tests that use the fakes, run by the project's existing test command: `<test command>`.
- A short section in the README: how the harness works, how to add a fixture, and how to run the tests offline.

## Done when

- `<test command>` passes with the network turned off and none of the services' credentials set.
- Each service above has at least one test that goes through its fake.
- The harness is committed on `<default branch>`, so every factory run's worktree has it.
