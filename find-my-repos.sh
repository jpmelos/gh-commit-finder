#!/bin/bash

# Script to find all GitHub repositories in an organization where the user has
# commits.
# Usage: ./find-my-repos.sh <organization> [github-username]

set -euo pipefail

if [ $# -lt 1 ]; then
    echo "Usage: $0 <organization> [github-username]"
    echo "Example: $0 my-org"
    echo "Example: $0 my-org my-username"
    exit 1
fi

ORG="$1"
USERNAME="${2:-}"

# If username not provided, get it from gh.
if [ -z "$USERNAME" ]; then
    echo "Getting your GitHub username..."
    USERNAME=$(gh api user --jq '.login')
    echo "Using username: $USERNAME"
    echo ""
fi

# Get the user's email addresses from GitHub.
echo "Fetching your GitHub email addresses..."
EMAILS=$(gh api user/emails --jq '.[] | select(.verified == true) | .email')
EMAIL_ARRAY=()
while IFS= read -r email; do
    EMAIL_ARRAY+=("$email")
done <<< "$EMAILS"

echo "Found ${#EMAIL_ARRAY[@]} verified email(s):"
printf '  - %s\n' "${EMAIL_ARRAY[@]}"
echo ""

echo "Fetching repositories from organization: $ORG"
echo ""

# Get all repos in the organization.
REPOS=$(
    gh repo list "$ORG" \
        --limit 1000 \
        --json nameWithOwner \
        --jq '.[].nameWithOwner'
)

if [ -z "$REPOS" ]; then
    echo "No repositories found in organization: $ORG"
    exit 0
fi

REPO_COUNT=$(echo "$REPOS" | wc -l | tr -d ' ')
echo "Found $REPO_COUNT repositories. Checking for your commits..."
echo ""

FOUND_REPOS=()
CURRENT=0

# Check each repo for commits by the user.
while IFS= read -r repo; do
    CURRENT=$((CURRENT + 1))
    echo -n "[$CURRENT/$REPO_COUNT] Checking $repo... "

    # Check if user has commits in this repo.
    # We'll search for commits by username or any of the user's emails.
    HAS_COMMITS=false

    # First try by username.
    COMMIT_COUNT=$(
        gh api "repos/$repo/commits?author=$USERNAME&per_page=1" \
            --jq 'length' 2> /dev/null || echo "0"
    )

    if [ "$COMMIT_COUNT" -gt 0 ]; then
        HAS_COMMITS=true
    else
        # Try each email address.
        for email in "${EMAIL_ARRAY[@]}"; do
            COMMIT_COUNT=$(
                gh api "repos/$repo/commits?author=$email&per_page=1" \
                    --jq 'length' 2> /dev/null || echo "0"
            )
            if [ "$COMMIT_COUNT" -gt 0 ]; then
                HAS_COMMITS=true
                break
            fi
        done
    fi

    if [ "$HAS_COMMITS" = true ]; then
        echo "✓ Found commits"
        FOUND_REPOS+=("$repo")
    else
        echo "✗ No commits"
    fi
done <<< "$REPOS"

echo ""
echo "========================================"
echo "Summary"
echo "========================================"
echo ""

if [ ${#FOUND_REPOS[@]} -eq 0 ]; then
    echo "You have not committed to any repositories in the '$ORG' organization."
else
    echo "You have committed to ${#FOUND_REPOS[@]} repository/repositories:"
    echo ""
    for repo in "${FOUND_REPOS[@]}"; do
        echo "  - https://github.com/$repo"
    done
fi
