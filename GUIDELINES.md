# Repository guidelines

This repository holds the Kubernetes manifests for the queue worker and its Redis job queue
in the `dawn-lab` namespace. Read this before changing anything.

## How to make a change

1. Create a branch from `main` (for example `fix/<short-description>`).
2. Make the change and keep it small: one concern per pull request.
3. Check it with `kubectl diff -f <file>` before applying.
4. Test it on a local cluster (see "Testing" below) and put the results in the pull request.
5. Open a pull request against `main`. Nothing is merged without a review.

## Rules for workloads

- **No lost work.** A worker must never be stopped in the middle of a job. A rollout or a
  node drain must let in-flight jobs finish first.
- **Health checks are required.** Every container needs a way for Kubernetes to tell
  "still starting", "ready for work" and "stuck" apart. Restarts during normal start-up
  are a bug.
- **Graceful shutdown.** The shutdown time a pod is given must be longer than the longest
  job it can be running, and the application must actually receive the stop signal.
- **Disruptions are limited.** Voluntary disruptions (node drains, upgrades) must never
  take more than one worker away at a time, and must never be able to block a drain
  forever.
- **Rollouts are gradual.** An update must not take most of the workers away at once.
- **Resources are set from real usage.** Requests and limits must cover the largest job
  the worker handles, and everything must still fit inside the namespace ResourceQuota
  (`manifests/namespace.yaml`), including pods that are being replaced.

## Testing

Every change that touches the worker must pass both tests with 12 jobs:

    ./scripts/run-test.sh rollout 12
    ./scripts/run-test.sh drain 12

A change passes when `LOST` is `0`, no pod is `OOMKilled`, and restarts stay at `0`.
Use `./scripts/status.sh` in a second terminal to watch the queue while a test runs.
Record the before and after results, and how long the rollout and drain took, in the
pull request.

## Commits and pull requests

- Commit messages: short imperative summary line (for example "Add PodDisruptionBudget
  for queue workers"), then a blank line and the reason if it isn't obvious.
- Pull request description: what changed, why each value was chosen, and the test
  results before and after.
- Never commit secrets, API keys or real customer data.
