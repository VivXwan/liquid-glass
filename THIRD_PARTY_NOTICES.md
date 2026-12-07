# Third-party notices

The shader, constants and behaviour in this package are ported from Liquid Glass UI
(https://github.com/bilalgursen/liquid-glass), used under the MIT License:

```
MIT License

Copyright (c) 2026 Bilal Abdullah Gürşen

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

## glimm

The page lean and ripple (`shaders/gather.frag`, `lib/src/glass_page_ripple.dart`) are ported,
through Liquid Glass UI's `glass-gather.ts`, from GlimmScope, the page effect of glimm
(https://glimm.dev) by Noman Ijaz, used under the MIT License: the gather, the ring of blur around
the point, and the crest and trough of the ripple, with their numbers. The MIT License's terms are
those quoted above, with glimm's copyright holder, Noman Ijaz, in place of Liquid Glass UI's.

## Distortion Waves

The wave a sweep turns a page behind (`shaders/wave.frag`, `lib/src/glass_wave.dart`, used by
`lib/src/glass_sweep.dart`) is ported, through Liquid Glass UI's `glass-wave-model.ts` and
`glass-wave-renderer.ts`, from Distortion Waves 0.1.0 by Jakub Antalik
(https://libraries.dev/waves, https://github.com/Jakubantalik/Libraries.dev,
packages/distortion-waves), used under the MIT License: its timeline (the front, the particles,
the lumps on the edges) and its renderer's main pass (the lens, the progressive blur, the colour on
the front and on the edges).

MIT License

Copyright (c) 2026 Jakub Antalik

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and
associated documentation files (the "Software"), to deal in the Software without restriction,
including without limitation the rights to use, copy, modify, merge, publish, distribute,
sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or
substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT
NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND
NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM,
DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT
OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.
