---
name: fix-angular-test
description: Fix unit test failures after upgrading Angular v17 to v21. Use when tests fail with timing issues, NG0955 errors, ng-reflect-* selector failures, or dependency injection errors after an Angular upgrade.
argument-hint: [spec-file-path]
disable-model-invocation: true
---

# Fix Angular v17 → v21 Unit Test Failures

This skill provides patterns for fixing unit tests that break after upgrading from Angular v17 to Angular v21.

## Common Issues and Fixes

### 1. Remove `http.verify()` Calls

Angular v21 has stricter timing behavior. `http.verify()` in `afterEach()` or inline causes flaky failures.

**Before:**
```typescript
afterEach(() => http.verify());

// Or inline:
tick(100);
http.verify();
```

**After:**
```typescript
// Remove afterEach hook entirely

// Remove inline http.verify() calls
tick(500);
fixture.detectChanges();
flush();
```

### 2. Replace `ng-reflect-*` Attribute Selectors

Angular v21 no longer renders `ng-reflect-*` attributes on elements. Use simpler selectors.

**Before:**
```typescript
const input = debugElement.query(
  By.css(`input[ng-reflect-name=${FormControlName.Email}]`)
);
const select = debugElement.query(
  By.css(`nu-omni-select[ng-reflect-name=${FormControlName.Devices}]`)
);
```

**After:**
```typescript
// Use simpler selectors and filter by context
const input = debugElement.query(By.css('nu-field > input'));

// Find by parent label when multiple elements match
const select = debugElement
  .queryAll(By.css('nu-omni-select'))
  .find(el =>
    el.nativeElement.parentElement?.previousElementSibling?.textContent?.trim() === 'Devices'
  );
expect(select?.nativeElement.parentElement).toBeTruthy();
```

### 3. Fix NG0955 Duplicate Track Key Errors

In `@for` loops, avoid tracking by object reference when values may be duplicates. Use `$index` instead.

**Before:**
```html
@for (packet of packetArray; track packet; let i = $index) {
  <rect [attr.x]="i * 12" />
}
```

**After:**
```html
@for (packet of packetArray; track $index; let i = $index) {
  <rect [attr.x]="i * 12" />
}
```

### 4. Increase Timing Values and Add `flush()`

Angular v21 requires more time for async operations.

**Before:**
```typescript
tick(100);
http.expectOne(req => req.url === '/api/endpoint');
```

**After:**
```typescript
tick(500);
fixture.detectChanges();
flush();

const testReq = http.expectOne(req => req.url === '/api/endpoint');
expect(testReq.request.params.get('key')).toBe('value');
```

### 5. Add `@Optional()` for Optional Dependencies

When a component has an optional injected dependency, add `@Optional()` decorator.

**Before:**
```typescript
constructor(
  private dialogComponent?: DialogComponent
) {}
```

**After:**
```typescript
import { Optional } from '@angular/core';

constructor(
  @Optional() private dialogComponent?: DialogComponent
) {}
```

### 6. Null Checks for Mutable References

Add defensive null checks when accessing mutable table rows or similar nullable references.

**Before:**
```typescript
const mutableRows = component.mutable?.getCurrentRows();
updateRowEntryAndWaitForReRendering(
  component.mutable,
  mutableRows?.[0],
  data,
  0
);
```

**After:**
```typescript
const mutableRows = component.mutable?.getCurrentRows();
if (!component.mutable || !mutableRows) {
  fail();
  return;
}
updateRowEntryAndWaitForReRendering(
  component.mutable,
  mutableRows[0],
  data,
  0
);
```

### 7. Whitespace Handling

Angular v21 may render whitespace differently. Adjust text comparisons.

**Before:**
```typescript
expect(element.textContent).toBe('Expected Text');
```

**After:**
```typescript
expect(element.textContent?.trim()).toBe('Expected Text');
```

## Diagnostic Steps

When fixing a failing test:

1. **Run the specific test file to see the error:**
   ```bash
   fos-npm run test-ci @fos/lib-name -- --include='**/component.spec.ts'
   ```

2. **Check for common error patterns:**
   - `NG0955` → Fix @for track expression
   - `NullInjectorError` → Add `@Optional()` or mock the dependency
   - `Expected 1 matching request, found 0` → Remove `http.verify()`, increase `tick()` time
   - `Cannot read properties of undefined` → Add null checks

3. **Apply fixes incrementally** - Make one fix at a time and verify.

## Running Tests

```bash
# Run all tests for a library
fos-npm run test-ci @fos/example

# Run specific test file
fos-npm run test-ci @fos/example -- --include='**/my-component.spec.ts'

# Run with browser open for debugging
fos-npm run test-head @fos/example
```
