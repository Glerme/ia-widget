#!/bin/sh
# Silently invokes claude CLI inside a pseudo-terminal to trigger OAuth token refresh
# without sending any prompt or consuming quota.
timeout 15 script -qc claude /dev/null </dev/null >/dev/null 2>&1
