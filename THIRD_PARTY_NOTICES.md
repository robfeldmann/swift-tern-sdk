# Third-party notices

This package holds test data, and short pieces of test code, from the projects below, each under its own license.

## JSONTestSuite

`Tests/TernWireTests/Fixtures/JSONTestSuite/` holds JSONTestSuite's parsing cases (<https://github.com/nst/JSONTestSuite>): the files of its `test_parsing/` at commit `1ef36fa01286573e846ac449e8683f8833c5b26a`, unchanged.

```text
MIT License

Copyright (c) 2016 Nicolas Seriot

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```

## Tern's SDKs

`Tests/TernWireTests/Fixtures/tern-sdk-0.2.0-elements-*` hold what a program on Tern's TypeScript SDK 0.2.0 sent a stand-in terminal; `Tests/Vectors/` holds what the TypeScript and Rust SDKs (<https://github.com/stencil-hq/tern-sdk>, commit `ca9fff91fc519af13b47a9cea52846f106f3533d`) returned on this package's inputs; `Oracles/` holds short inputs taken from the SDKs' tests, and `Oracles/typescript/elements-documents.ts` adapts the message scanner of `typescript/test/terminal.ts`; `Tests/ledger.tsv` lists the SDKs' test names and files. The SDKs' own words in these come under their license.

```text
MIT License

Copyright (c) 2026 Stencil Labs, Inc.

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```
