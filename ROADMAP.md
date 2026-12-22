# OpenKernel Roadmap

This document explains the future goals of OpenKernel as well as possible.

## First, our vision

Developing OpenKernel for everyone to use is a good thing for me. In the future, I want OpenKernel to be known as a kernel project that everyone loves and talks about, and that is stable in the eyes of the public yet rapidly developing. One of our goals is to enable OpenKernel to be used on computers with old x86 CPU (i686) architecture; that is, I aim to bring old computers back into modern life. To do this, I must turn OpenKernel into a kernel that is ready for daily use and accessible. After doing that, together with a well-designed OpenKernel-based operating system, the goal of bringing old computers back into modern life becomes more realistic.

## Our goals

* We aim to build a stable, reliable, and high-performance kernel.
* To develop a system where developers will enjoy operating system development; our aim is to make a simple yet functional kernel.
* The API syntax will be simple, but without losing functionality.
* To be a modern kernel that is widely used and loved, and that also stands out.
* To ensure that all of the basic drivers required for OpenKernel are completed.
* To make OpenKernel systematic and, at the same time, easy for people to understand.
* And of course, to ensure that people enjoy examining/using OpenKernel.
* Adding basic computer hardware drivers and having them work stably.
* To be usable on almost every computer without the need for an additional driver installation stage.
* Computers with an x86 (i686) CPU architecture cannot access more than 4 GB of memory without the PAE (Physical Address Extension) memory management feature; however, do not worry, by adding next-generation memory management features to OpenKernel—that is, PAE (Physical Address Extension) memory management—we aim to enable you to access all of the physical RAM available on your system even if you are not using an x64 system (4 GB of memory is still usable per process). Additionally, by expanding and improving the virtual memory feature, we aim to let people have a more comfortable experience even with less RAM.
* To give developers freedom while making it harder to exploit security vulnerabilities in the system. (A 100% guarantee cannot be given, but we aim to reduce security vulnerabilities before they occur.)

## What we do not aim for

* To not be an imitation of Linux/NT/XNU/BSD or other kernel derivatives. (Being inspired by them or adding compatible code is not a problem, but we should not be a 100% copy of the products. See: TODO.md)
* We do not aim to adopt an approach similar to other kernel projects.
* We do not aim to be a monopoly. (Competition is essential for development to continue.)

## Our first goal

First, we aim to complete all the tasks we have defined for OpenKernel 6.0, and then to publicly release the stable OpenKernel 6.0 version. (Do not forget to visit the TODO.md or TODO-HISTORY.md files.) After the OpenKernel 6.0 version is released, we aim to work on the OpenKernel 7.0 version together with the work we did for 6.0, without setting up an additional documentation system, and to turn OpenKernel into a real kernel product. With 8.0, we aim to make OpenKernel fully featured for use on computers with old hardware and to have it adopted by users.

Note: Currently, an OpenKernel-based operating system is suitable for running on many computers (you must provide the bootloader and operating system components yourself, or use an OpenKernel-based operating system made by a developer). Our goal with 8.0 is to present OpenKernel in a form suitable for the end user—that is, the consumer—and to have it adopted by people; this will be the most reliable version we aim for. As we said, OpenKernel is not a ready-made operating system, it is a kernel; with this kernel, you can develop and use your own operating system, or you can use an OpenKernel-based operating system on your own computer. (We recommend using it on a virtual machine against the risk of data loss.)

## Can it change in the future?

Our goals may change in the future, but we do not expect such a change for OpenKernel; our aim is to develop the goals listed above completely stably without rushing. However, ROADMAP.md can be updated regularly so that it can convey the goals of this project to developers as well as possible.