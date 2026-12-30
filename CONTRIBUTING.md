# Contributing to Fluent Cursor

[Report a bug or suggest a feature](https://github.com/andriy-mazur/fluent-cursor/issues/new/choose). Please search existing issues first. Attach a sketch of your displays if it helps. Avoid uploading personal profiles or logs with private paths.

To contribute code, fork the repository, create a branch in your fork, and open a pull request against `main`. Explain the problem and how you tested the change. Keep the change focused and add a regression test for geometry fixes. Pull requests are reviewed before merging.

Run `make test` and `make app` on macOS. For pointer changes, test slow and fast motion, dragging, both directions, stationary edges and display reconnection. Mention which checks you could run. See the [developer guide](docs/guide.md#build-and-run).

Please keep the app local, avoid unnecessary permissions, and preserve existing profiles. Contributions are covered by the [MIT license](LICENSE).
