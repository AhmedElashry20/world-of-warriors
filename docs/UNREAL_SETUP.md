# Running Unreal Engine 5 for World of Warriors

> For the owner. Written 2026-10-30 (`docs/DECISIONS.md`, same date). The Mac in hand cannot run Unreal Engine 5: Unreal 5.8 shuts itself at start with `UnsupportedIntelMac`, and Epic's requirements name Apple Silicon (M1 or newer). Unreal needs one of the machines below.
>
> Prices are what public listings and price trackers showed on 2026-10-30. They move; check the seller's own page before paying.

## What the machine needs

| | Least that works | Better (the look of the reference video) |
| --- | --- | --- |
| GPU | NVIDIA RTX 3060 12 GB | RTX 4070 / 4070 Super (12 GB) or better |
| CPU | 6 cores (Core i5-12400F / Ryzen 5 5600) | 8 cores or more |
| Memory | 32 GB | 64 GB |
| Disk | 1 TB NVMe SSD | 2 TB NVMe SSD (the engine alone is 40-60 GB; shaders and the project grow) |
| System | Windows 11 64-bit | |

Lumen, Nanite, virtual shadow maps and TSR (the S.T.A.L.K.E.R. 2 look) need DirectX 12 and a GPU of this class.

## Way 1: a Windows PC of your own

- **Price in Saudi Arabia:** a built PC with an RTX 3060 or 3060 Ti was listed at about **2,300-3,000 SAR**, used, in Riyadh and Al Khobar (OpenSooq listings, April-June 2026). New from a shop costs more. Ask for the parts above (32 GB RAM, 1 TB SSD); many builds come with 16 GB, which is too little for the editor.
- **For:** paid once; no lag; the phone plugs straight into it for Android builds.
- **Against:** the price at once; it has to be in a place you can reach.

## Way 2: a cloud PC with a GPU (opened from the Mac like a remote screen)

| Service | GPU | Price (about) | Notes |
| --- | --- | --- | --- |
| **AWS EC2 g5.xlarge** + **Amazon DCV** (formerly NICE DCV) | NVIDIA A10G, 24 GB | about **$1.0 an hour** (Linux, us-east-1); Windows adds its licence; storage extra | DCV costs nothing extra on EC2. Pay only while it is on; stop it at night. A Middle East region (Bahrain `me-south-1`, UAE `me-central-1`) is nearer, if g5 is offered there. |
| **Azure NV36ads A10 v5** | NVIDIA A10, 24 GB | about **$4.86 an hour** with Windows (East US) | The smaller NV12ads / NV18ads sizes take a third or half of the GPU, cheaper, weaker. |
| **Shadow PC** (Power) | RTX A4500, 20 GB, 28 GB RAM | about **$55 a month**, flat | **Not offered in Saudi Arabia** (US, Canada and some European countries only). |
| **Vagon** (Spark) | RTX A10G | about **$1.67 an hour**, storage from $7.99 a month | Billed by the minute. |
| **Paperspace** | RTX A4000, 16 GB | about **$0.80 an hour** | Billed by the hour. |

- **For:** no hardware; ready in an hour; a stronger GPU than a 3060.
- **Against:** a monthly bill. Eight hours a day comes to about $200-400 a month on AWS or Vagon. It needs a steady internet line, and the phone cannot be plugged in, so Android builds are copied to it.

## What you do yourself (nobody else may do these for you)

1. **The machine.**
   - The PC: bought and Windows 11 set up.
   - Or the cloud account: you make it, add the card and start the machine.
2. **An Epic Games account** at epicgames.com. Its password stays with you.
3. **The Epic Games Launcher** on the Windows machine, signed in with that account.
4. **Unreal Engine 5.7** (the version the cloud Claude's `unreal/` project is set for) from the Launcher's "Unreal Engine → Library" tab. About 60 GB.
5. **Visual Studio 2022** (Community is free), with these workloads:
   - "Game development with C++";
   - "Desktop development with C++";
   - in the installer's "Individual components": a Windows 10/11 SDK and the MSVC v143 build tools.
6. **For the phone (Android), later:**
   - Android Studio;
   - Android Studio Koala (2024.1.2), with OpenJDK 21;
   - from its SDK Manager: Android SDK Platform 35, Build-tools 35.0.1 and NDK r27c (27.2.12479018). These are Epic's versions for UE 5.7; the engine's own `SetupAndroid.bat` is the final word;
   - then run `SetupAndroid.bat` from `Engine/Extras/Android` in the engine folder.
7. **Git, with Git LFS:** `git lfs install`, then clone `AhmedElashry20/world-of-warriors`. The `.uasset` and `.umap` files come through LFS.
8. **Then:**
   - install Claude Code on that machine and open it in the repository;
   - or turn on OpenSSH Server in Windows and give this side its address. The key is put there by you, not a password typed in chat.

## After that (the Claudes)

- Open `unreal/WorldOfWarriors.uproject`, build in Visual Studio, and check that the rules' tests give the same numbers as Godot's.
- Measure the frame rate on the target GPU before any art goes in.

## Sources (2026-10-30)

- Epic, macOS development requirements for Unreal Engine (5.8 documentation): https://dev.epicgames.com/documentation/en-us/unreal-engine/macos-development-requirements-for-unreal-engine
- Epic, hardware and software specifications: https://dev.epicgames.com/documentation/en-us/unreal-engine/hardware-and-software-specifications-for-unreal-engine
- RTX 3060 builds in Saudi Arabia: https://sa.opensooq.com/en/al-khobar/computers-and-laptops/gaming-pc
- AWS g5.xlarge price: https://calculator.holori.com/aws/ec2/g5.xlarge/us-east-1
- DCV at no extra cost on EC2: https://aws.amazon.com/marketplace/pp/prodview-3k22gxh7x7kdy
- Azure NV36ads A10 v5 price: https://cloudprice.net/vm/Standard_NV36ads_A10_v5
- Android requirements (UE 5.7: SDK 35, NDK r27c): https://dev.epicgames.com/documentation/unreal-engine/android-development-requirements-for-unreal-engine
- Shadow offers: https://shadow.tech/us/shadowpc/offers/
- Shadow countries: https://support.shadow.tech/hc/en-us/articles/33563634214161-Frequently-Asked-Questions-FAQ
- Vagon, Paperspace prices: https://vagon.io/blog/best-cloud-pc-services
