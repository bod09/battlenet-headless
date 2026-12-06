# Security

The container guards a desktop that is logged in to a Battle.net account, so a way past its login matters.

## Reporting a problem

Do not open a public issue. Use [Report a vulnerability](https://github.com/bod09/battlenet-headless/security/advisories/new) (under the repository's Security tab), which is private. Say which image tag was used and how to reproduce it.

## What is covered

- The login in front of the stream: the `AUTH` modes, the lock when a setting is wrong, and the sign-in proxy.
- Anything in this repository's scripts that lets a visitor reach the session or read a secret without logging in.

Problems in the parts the image is built from (Selkies, the base image, GE-Proton, oauth2-proxy) are best reported to those projects. Tell us as well if this image needs to pick up the fix sooner than its weekly rebuild.

## Supported versions

Only the newest release and `latest` get fixes.
