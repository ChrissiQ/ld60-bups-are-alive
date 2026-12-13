# Kernels are GLSL files joined by the generator

A kernel is read, compared and searched as the code the GPU runs, so each one is a GLSL file in `gpu/src`, and the parts kernels share are files it includes. A tool of the project (`tools/kernel_sources.gd`) joins them into `gpu/shaders`, which the engine imports, and adds what the files leave out: each buffer's declaration, from the one table of types (`GpuKernels.TYPES`), and the numbers the kernel uses by name, from the scripts the host reads them from (`GpuLayout`). A type or a number is then written once, and a kernel's file holds only its own code.

## Considered options

- **The engine's importer resolves the includes**: it does not import a kernel again when only a file it includes has changed, so the game would run the old code without a word. It also leaves every file to declare its buffers' types and the layouts' numbers again.
- **Kernels as text in GDScript, put together by code**: shared parts can be edited by text replacement, so the text a reader finds is not the code that runs, a replacement can stop matching without an error, and an editor sees a string.

## Consequences

- After an edit of a file in `gpu/src` the generator has to run, and then the import. `tests/gpu_shaders_test.gd` fails until both were done.
- The folder has the marker file that makes the engine skip it, so an exported game has no sources: what it knows of a kernel besides its compiled code is in `GpuKernelTable`.
