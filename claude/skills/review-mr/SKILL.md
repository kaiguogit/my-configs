---
name: review-mr
description: Pull and review GitLab MRs that require your review (assigned reviewer but not yet approved). Analyzes changes and summarizes potential issues.
argument-hint: [project-id or MR-URL, optional]
disable-model-invocation: true
---

# Review GitLab Merge Requests

This skill pulls MRs that require your review and provides an analysis of the changes.

## Prerequisites

This skill requires the GitLab MCP server to be configured. Ensure you have:
- GitLab MCP server connected (tools prefixed with `mcp__gitlab__`)
- FortiAuthenticator SSO access for authentication

## Workflow

When invoked, perform these steps:

### 1. Authenticate with GitLab

First, check authentication and authenticate if needed:

```
Use mcp__gitlab__check_authenticated to verify session.
If not authenticated, use mcp__gitlab__gitlab_auth with TOTP token.
```

If the user needs to provide a TOTP token, ask them for it.

### 2. Determine the Current User

To find MRs for the current user, you need their username. Either:
- Use the username from the authenticated session (if available from the MCP tools)
- Ask the user for their GitLab username

### 3. Find MRs Requiring Review

Use filters to efficiently find MRs that need your review:

```
Use mcp__gitlab__list_merge_requests with:
- project_id: from argument (e.g., "fos/fortios-ci")
- state: "opened"
- reviewer_username: the current user's GitLab username
- wip: "no" (exclude drafts)
```

**Important**: The list response does NOT include `approved_by` field. To check if you've already approved an MR, you must use `mcp__gitlab__get_merge_request` for each MR, which includes the full `approved_by` list.

**To filter out already-approved MRs**:
1. Get the list of MRs with `reviewer_username` filter
2. For each MR, call `mcp__gitlab__get_merge_request` to get the `approved_by` list
3. Check if the current user's username appears in `approved_by[].username`
4. Skip MRs where you've already approved

**Skip MRs where the user has already approved** - note them in the summary but don't review in detail.

### 4. For Each MR, Gather Information

For each MR found, collect:

1. **MR Details** - Use `mcp__gitlab__get_merge_request` to get title, description, author, source/target branches
2. **MR Diff** - Use `mcp__gitlab__get_merge_request_diff` to get the actual code changes
3. **Pipeline Status** - Check `head_pipeline.status` from the MR details

### 5. Analyze and Summarize

For each MR, provide a structured review:

## Summary Table

| Field | Value |
|-------|-------|
| MR | `!123` - Title |
| Author | username |
| Branch | `source` → `target` |
| Pipeline | ✅ passed / ❌ failed / ⏳ running / ⚠️ Draft |

## Changes Overview

- List files changed with brief descriptions
- Highlight the main purpose of the change

## Code Review Notes

### ⚠️ Items Needing Attention

Flag any of the following:
- **Security concerns**: SQL injection, XSS, command injection, hardcoded credentials, improper access control
- **Breaking changes**: API changes, deprecated functionality removal, interface modifications
- **Performance issues**: N+1 queries, memory leaks, inefficient algorithms, unnecessary re-renders
- **Test coverage**: Missing tests for new functionality, uncovered edge cases
- **Code quality**: Antipatterns, missing error handling, potential bugs, race conditions
- **Style/Convention**: Deviations from project conventions, inconsistent naming
- **Documentation**: Missing or outdated comments/docs for public APIs

### ✅ Looks Good

- Well-structured code
- Good test coverage
- Clear documentation
- Proper error handling

## Recommendation

Provide your overall assessment:
- **Ready to merge**: No concerns found, pipeline passed
- **Needs discussion**: Questions for the author, minor suggestions
- **Changes requested**: Specific issues must be addressed before merge
- **Blocked**: Pipeline failed, draft, or conflicts

## Questions for Author

List any clarifying questions or suggestions for improvement.

---

## Usage Examples

```
/review-mr                           # Review all MRs assigned to you
/review-mr my-group/my-project       # Review MRs in specific project
/review-mr https://gitlab.example.com/group/project/-/merge_requests/123  # Review specific MR
```

## Review Guidelines

- Always check pipeline status before approving
- **Skip MRs you've already approved** - note them in the summary but don't re-review
- Skip draft MRs or those with failed pipelines (note them but don't review in detail)
- Pay special attention to security-sensitive code (auth, data handling, API endpoints, user input)
- Consider backwards compatibility for public APIs
- Check for proper error handling and edge cases
- Look for tests that verify the fix/feature works correctly
- Consider if the change could have unintended side effects

## Tips for Thorough Reviews

1. **Understand the context**: Read the issue/ticket referenced in the description
2. **Check the diff carefully**: Look at both additions and deletions
3. **Verify the fix**: Does the change actually solve the described problem?
4. **Consider edge cases**: What happens with empty inputs, null values, errors?
5. **Look for related changes**: Are there other places that need similar updates?
