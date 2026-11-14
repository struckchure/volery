# Phase 6 reference provenance

Only the following two Metal images were independently reviewed and explicitly
approved by the user, relayed by the integration coordinator on 14 November 2026.
They were copied from the exact approved captures, without running `--update`.
This approval does not cover sprites, gizmos, other references, or the complete
Phase 6 acceptance matrix.

| Reference | SHA256 | Approved capture |
|---|---|---|
| `2d_shapes.png` | `2ce004fe6486d10169d3a4c7ef050419108c5aa425fed15e84db37a75e9f57f8` | `build/screenshots/2d_shapes-metal/screenshot-2d_shapes.png` |
| `mesh2d.png` | `353114d0239abdf0bd49860b236235cdd726094503d0b401bc01330668d2bdcb` | `build/screenshots/mesh2d-metal/screenshot-mesh2d.png` |

Both examples completed their own phase and numerical image assertions before
exiting successfully. The capture batch itself was not green: these references
were then absent, and the separate sprite/gizmo cases exposed other blockers.
A normal comparison run after installation remains required.

Capture source was the integration worktree based on
`189eebefae1579d4f2aee6e58ccda698ca3d4f6d`, including uncommitted integration
changes. Exact example hashes at capture and approval:

```text
a573fbae7c55e8c2db317eeead1743cd284e18ad8cc8ffeb89169d12d243b2c0  examples/2d/2d_shapes.v
9b80d3cdeee431a3a527150652ea333ffb1772a181c5a635e142b8a11f015bce  examples/2d/mesh2d.v
```

The isolated compiler used base
`fe883631f954aac0f078e527e6a33a57c40fb983` plus the reviewed source patch
`4bd7dce10ef7aad73d663b300ae0cc731ff062c9933248b1645bfb70b8c538f0`.
The installed compiler and `.v-version` were unchanged. Capture used the
available focused shader table; exhaustive committed-manifest generation and
the final exact repository check remain separate gates.

Metal and GL-immediate numerical runs passed for both named examples.
These are distinct from approved-reference comparisons. D3D11 execution was
not performed on this host.
