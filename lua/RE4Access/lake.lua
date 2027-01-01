-- RE4 Access: the lake as a fixed water map (1/1/2027). Made by tools/v0397/mklake.py from a scan in the game.
--
-- The live search (game.lua, G.boat_plan_start) took about 8 seconds; each "Blocked" started it again, so a
-- player who drove on never got a route. And the shore walls are one-sided: the search slipped behind the shore
-- and went over land. Here every 1.5 m cell is known: "." = land, 0 to 9 = water, cells to the nearest shore.
-- Row by row; after each character letters give how often it repeats (a = 1 ... z = 26, more letters add up).

local L = {}
local C, X0, Z0 = 1.5, 58, -112
local PACK = {
".zzzzzzzzs",
".zzzzzzzzs",
".zzzzzzzzs",
".zzzzzzzzs",
".zzzzzzzzs",
".zzzzzzzzs",
".zzzzzzzzs",
".zzzzzzzzs",
".zzzzzzzzs",
".zzzzzzzzs",
".zzzzzzzzs",
".zzzzzzzzk0a.g",
".zzzzzzzzi0c.g",
".zzzzzzzzh0a1b0a.g",
".zzzzzzzzg0a1c0a.g",
".zzzzzzzzg0a1a2a1b0a.f",
".zzzzzzzzf0a1b2b1a0a.f",
".zzzzzzzze0a1b2c1b0a.e",
".zzzzzzzzd0a1b2b3a2b1a0a.e",
".zzzzzzzzd0a1a2b3c2a1a0a.e",
".zzzzzzzzd0a1a2a3d2a1a0a.e",
".zzzzzzzzd0a1a2b3b2b1a0a.e",
".zzzzzzzzd0a1b2a3a2b1b0a.e",
".zzzzzzzze0a1a2c1b0a.f",
".zzzzzzzzd0a1b2b1b0a.g",
".zzzzzzzzd0a1a2b1b0b.g",
".zzzzzzzzd0a1a2a1b0a.i",
".zzzzzzzzd0a1c0a.j",
".zzzzzzzzd0a1b0a.k",
".zzzzzzzzd0a1b0a.k",
".zzzzzzzzd0a1a0a.l",
".zzzzzzzzd0a1a0a.l",
".zzzzzzzzc0a1b0a.l",
".zzzzzzzza0b1c0a.l",
".zzzzzzzy0b1c0b.m",
".zzzzzx0a.zy0a1b0c.o",
".zzzu0i.zq0c1a0a.zw0a1b0a.r",
".zzzr0c1i0k.zc0c1e0a.zu0a1a0b.s",
".zzzp0b1d2g1l0j.q0b1d2c1b0a.zr0b1a0a.u",
".zzzp0a1b2b1c2b3b2l1k0d.k0b1c2d3a2b1b0b.zo0a1b0a.v",
".zzzp0a1a2b1b0a1b2a3m2k1e0c.c0e1c2c3e2b1c0e.v0c.j0a1b0a.w",
".zzzp0a1a2b1a0a.a0a1a2a3a4k3k2e1d0c1f2c3c4c3b2c1f0j.i0c1c0a.g0b1c0a.w",
".zzzp0a1a2a1b0b1b2a3a4a5i4k3e2d1e2f3c4c5a4b3c2f1k0e.b0b1d2a1b0b.c0b1c2a1a0a.w",
".zzzm0c1b2a1a0a.a0a1a2b3a4a5a6g5k4e3d2g3f4c5d4c3f2k1f0b1c2e1c0c1c2c1a0a.w",
".zzzm0a1c2b1a0b1b2a3b4a5a6a7e6k5e4d3i4f5c6b5c4f3k2f1d2c3c2c1e2c3a2a1b0a.v",
".zzzl0a1b2d1d2b3a4b5a6a7a8c7k6e5d4k5f6f5f4k3f2f3c4a3c2g3c2b1a0a.v",
".zzzl0a1a2b3b2f3b4a5b6a7a8a9a8k7e6d5m6f7d6f5k4f3h4e3i4a3b2a1a0a.v",
".zzzl0a1a2a3j4b5a6b7a8a9k8e7d6o7f8b7f6k5f4j5c4l3a2a1a0a.v",
".zzzl0a1a2a3a4j5b6a7b8a9o8d7q8l7k6f5l6a5l4a3a2a1a0a.v",
".zzzl0a1a2a3a4a5j6b7a8b9r8s9j8k7f6y5a4a3a2a1b0a.u",
".zzzl0a1a2a3a4a5a6j7b8a9zzf8f7y6a5a4a3a2b1a0a.u",
".zzzl0a1a2a3a4a5a6a7j8b9zzk8y7a6a5a4a3b2a1a0a.u",
".zzzl0a1a2a3a4a5a6a7a8j9zzzj8a7a6a5a4b3a2a1b0a.t",
".zzzj0b1b2a3a4a5a6a7a8a9zzzs8a7a6a5b4a3a2b1a0a.t",
".zzz0b.g0a1c2b3a4a5a6a7a8a9zzzs8a7a6b5a4a3b2a1b0a.s",
".zzx0b1b0a.d0b1b2c3b4a5a6a7a8a9zzzs8a7b6a5a4b3a2b1a0a.s",
".zzr0d.a0a1e0a.a0b1f2b3a4a5a6a7a8a9zzzs8b7a6a5b4a3b2a1a0a.s",
".zzk0c.d0a1a0a.b0a1a2c1b0a1f0a1b2a3a4a5a6a7a8a9zzzt8a7a6b5a4b3a2a1a0a.s",
".zzk0a1b0b.a0a1b0a.a0a1b2a3a2b1c2a1b0b.a0a1a2a3a4a5a6a7a8a9zzzt8a7b6a5b4a3a2a1a0a.s",
".zzk0a1d0a1c0a.a0a1a2b3b2d1b0a.b0a1b2a3a4a5a6a7a8a9zzzt8b7a6b5a4a3a2a1a0a.s",
".zzk0a1b2a1c2a1b0a1b2a3f2a1a0a.b0a1b2b3a4a5a6a7a8a9zzzu8a7b6a5a4a3a2a1a0a.s",
".zzl0a1a2f1c2b3a4d3a2a1b0b1b2b3b4a5a6a7a8a9zzzu8b7a6a5a4a3a2a1a0a.s",
".zzl0a1c2b3a2e3b4a5b4a3a2b1d2b3b4b5a6a7a8a9zzzv8a7a6a5a4a3a2a1a0a.s",
".zzm0b1b2b3f4b5b4a3b2f3b4b5b6a7a8a9zzzv8a7a6a5a4a3a2a1b0a.r",
".zzo0a1b2b3b4d5c4b3h4b5b6b7a8a9zzzv8a7a6a5a4a3a2b1a0a.r",
".zzp0a1b2b3a4a5d6a5b4j5b6b7b8a9zzzv8a7a6a5a4a3b2a1b0a.q",
".zzq0a1b2a3a4a5a6e5l6b7b8b9zzzv8a7a6a5a4b3a2b1a0a.q",
".zzr0a1a2a3a4a5a6a7c6n7b8b9zzzw8a7a6a5b4a3b2a1a0a.q",
".zzr0a1a2a3a4a5a6a7a8a7p8b9zzzx8a7a6b5a4b3a2a1a0a.q",
".zzk0a.f0a1a2a3a4a5a6a7a8r9zzzy8a7b6a5b4a3a2a1a0a.q",
".zzi0b1a0b.d0a1a2a3a4a5a6a7a8a9zzzzp8b7a6b5a4a3a2a1a0a.q",
".zzh0a1e0a.c0a1a2a3a4a5a6a7a8a9zzzzq8a7b6a5a4a3a2a1a0a.q",
".zzg0a1b2c1b0a.b0a1a2a3a4a5a6a7a8a9zzzzq8b7a6a5a4a3a2a1a0a.q",
".zzf0a1b2b3a2b1b0b1b2a3a4a5a6a7a8a9zzzzr8a7a6a5a4a3a2a1b0a.p",
".zzf0a1a2b3c2b1d2b3a4a5a6a7a8a9zzzzr8a7a6a5a4a3a2b1a0a.p",
".zzf0a1b2b3c2f3b4a5a6a7a8a9zzzzr8a7a6a5a4a3b2a1b0a.o",
".zzg0a1b2a3j4b5a6a7a8a9zzzzr8a7a6a5a4b3a2b1a0a.o",
".zzh0a1a2b3a4i5b6a7a8a9zzzzr8a7a6a5b4a3b2a1a0a.o",
".zzh0a1b2a3b4a5h6b7a8a9zzzzr8a7a6b5a4b3a2a1b0a.n",
".zzi0a1a2b3a4b5a6g7b8a9zzzzr8a7b6a5b4a3a2b1a0a.n",
".zzi0a1b2a3b4a5b6b7e8b9zzzzr8b7a6b5a4a3b2a1a0a.n",
".zzj0a1a2b3a4b5b6a7a8e9zzzzt8a7b6a5a4a3a2b1a0a.n",
".zzj0a1b2a3b4b5a6a7a8a9zzzzx8a7a6b5a4a3a2a1b0a.n",
".zzk0a1a2b3b4a5a6a7a8b9zzzzw8a7a6a5b4a3a2a1a0a.o",
".zzk0a1b2b3a4a5a6a7b8a9zzzzw8a7a6a5a4b3a2a1a0a.o",
".zzl0a1b2a3a4a5a6b7a8a9zzzzw8a7a6a5a4a3b2a1a0a.o",
".zzm0a1a2a3a4a5b6a7a8a9zzzzw8a7a6a5a4a3a2b1a0a.o",
".zzm0a1a2a3a4b5a6a7a8a9zzzzw8a7a6a5a4a3a2a1b0a.o",
".zzm0a1a2a3b4a5a6a7a8a9zzzzw8a7a6a5a4a3a2a1a0a.p",
".zzm0a1a2b3a4a5a6a7a8a9zzzzw8a7a6a5a4a3a2a1a0a.p",
".zzm0a1b2a3a4a5a6a7a8a9zzzzw8a7a6a5a4a3a2a1a0a.p",
".zzn0a1a2a3a4a5a6a7a8b9zzzzv8a7a6a5a4a3a2a1a0a.p",
".zzn0a1a2a3a4a5a6a7b8a9zzh8w9zq8a7a6a5a4a3a2a1a0a.p",
".zzn0a1a2a3a4a5a6b7a8a9zzf8c7u8d9zn8a7a6a5a4a3a2a1a0a.p",
".zzn0a1a2a3a4a5b6a7a8a9zze8b7c6s7d8b9zm8a7a6a5a4a3a2a1a0a.p",
".zzn0a1a2a3a4b5a6a7a8e9zz8b7b6c5q6d7b8b9zl8a7a6a5a4a3a2a1b0a.o",
".zzn0a1a2a3b4a5a6a7e8e9zv8a7b6b5c4o5d6b7b8a9zl8a7a6a5a4a3a2a1b0a.o",
".zzn0a1a2b3a4a5a6e7e8b9zu8a7a6b5b4c3m4d5b6b7a8a9zl8a7a6a5a4a3a2a1a0a.p",
".zzn0a1b2a3a4a5e6e7b8e9zq8a7a6a5b4b3c2k3d4b5b6a7a8c9zj8a7a6a5a4a3a2a1b0a.o",
".zzo0a1a2a3a4e5e6b7e8b9zp8a7a6a5a4b3b2c1i2d3b4b5a6a7c8b9zi8a7a6a5a4a3a2a1a0a.p",
".zzo0a1a2a3e4e5b6e7b8a9zp8a7a6a5a4a3b2b1c0g1d2b3b4a5a6c7b8b9zh8a7a6a5a4a3a2a1a0a.p",
".zzo0a1a2e3e4b5e6b7a8a9zp8a7a6a5a4a3a2b1b0b.g0c1b2b3a4a5c6b7b8a9zh8a7a6a5a4a3a2a1a0a.p",
".zzo0a1e2e3b4e5b6a7a8a9zp8a7a6a5a4a3a2a1b0a.l0a1b2a3a4c5b6b7a8a9zh8a7a6a5a4a3a2a1a0a.p",
".zzo0a1a0c1e2b3e4b5a6a7a8a9zp8a7a6a5a4a3a2a1a0a.n0a1a2a3c4b5b6a7a8a9zh8a7a6a5a4a3a2a1a0a.p",
".zzp0a.c0a1a0b1b2e3b4a5a6a7a8a9zp8a7a6a5a4a3a2a1a0a.n0a1a2c3b4b5a6a7a8a9zh8a7a6a5a4a3a2a1a0a.p",
".zzt0b.b0a1a2a1c2b3a4a5a6a7a8a9zp8a7a6a5a4a3a2a1b0a.l0a1d2b3b4a5a6a7a8a9zh8a7a6a5a4a3a2a1a0a.p",
".zzx0a1c0a1b2a3a4a5a6a7a8a9zp8a7a6a5a4a3a2b1b0a.h0c1a0c1b2b3a4a5a6a7a8a9zh8a7a6a5a4a3a2a1a0a.p",
".zzx0a1b0a.a0a1a2a3a4a5a6a7a8a9zp8a7a6a5a4a3b2b1b0h1c0a.c0a1b2a3a4a5a6a7a8a9zh8a7a6a5a4a3a2a1a0a.p",
".zzx0a1a0a.b0a1a2a3a4a5a6a7a8a9zp8a7a6a5a4b3a2b1l0a.e0a1a2a3a4a5a6a7a8a9zg8b7a6a5a4a3a2a1a0a.p",
".zzx0b.c0a1a2a3a4a5a6a7a8a9zp8a7a6a5a4a3b2a1b0f1d0a.f0a1a2a3a4a5a6a7a8a9zg8a7b6a5a4a3a2a1a0a.p",
".zzx0a.d0a1a2a3a4a5a6a7a8a9zp8a7a6a5a4a3a2b1a0a.f0a1b0a.g0a1a2a3a4a5a6a7a8a9zg8a7a6b5a4a3a2a1a0a.p",
".zzzc0a1a2a3a4a5a6a7a8a9zp8a7a6a5a4a3a2a1b0a.g0a1a0a.g0a1a2a3a4a5a6a7a8a9zg8a7a6a5b4a3a2a1a0a.p",
".zzzc0a1a2a3a4a5a6a7a8b9zo8a7a6a5a4a3a2a1a0a.h0a1b0a.c0c1b2a3a4a5a6a7a8a9zf8b7a6a5a4b3a2a1a0a.p",
".zzzc0a1a2a3a4a5a6a7b8b9zn8a7a6a5a4a3a2a1b0a.h0a1a0a.c0a1c2b3a4a5a6a7a8a9zf8a7b6a5a4a3b2a1a0a.p",
".zzzc0a1a2a3a4a5a6b7b8b9zm8a7a6a5a4a3a2b1a0a.h0a1b0c1b2c3b4a5a6a7a8a9zf8a7a6b5a4a3a2b1a0a.p",
".zzzb0a1b2a3a4a5b6b7b8a9zm8a7a6a5a4a3b2a1b0b.g0a1e2b3c4b5a6a7a8a9zf8a7a6a5b4a3a2a1b0a.p",
".zzzb0a1a2b3a4b5b6b7a8a9zm8a7a6a5a4b3a2b1c0g1b2e3b4c5b6a7a8a9zf8a7a6a5a4b3a2a1a0a.q",
".zzzb0a1b2a3b4b5b6a7a8a9zm8a7a6a5b4a3b2c1i2b3e4b5c6b7a8a9zf8a7a6a5a4a3b2a1a0a.q",
".zzzc0a1a2b3b4b5a6a7a8b9zl8a7a6b5a4b3c2k3b4e5b6c7b8a9zf8a7a6a5a4a3a2b1a0a.q",
".zzzc0a1b2b3b4a5a6a7b8b9zk8a7b6a5b4c3m4b5e6b7c8b9zf8a7a6a5a4a3a2a1b0a.q",
".zzzc0b1b2b3a4a5a6b7b8b9zj8b7a6b5c4o5b6e7b8c9zg8a7a6a5a4a3a2a1a0a.r",
".zzze0a1b2a3a4a5b6b7b8b9zj8a7b6c5q6b7e8b9zi8a7a6a5a4a3a2a1a0a.r",
".zzzf0a1a2a3a4b5b6b7b8a9zj8b7c6s7b8e9zj8a7a6a5a4a3a2a1a0a.r",
".zzzf0a1a2a3b4b5b6b7a8b9zj8c7u8b9zn8a7a6a5a4a3a2a1a0a.r",
".zzzf0a1a2b3b4b5b6a7b8a9zl8w9zo8a7a6a5a4a3a2a1a0a.r",
".zzzf0a1b2b3b4b5a6b7a8m9zzzl8a7a6a5a4a3a2a1a0a.r",
".zzzg0a1b2b3b4a5b6a7m8b9zzzk8a7a6a5a4a3a2a1a0a.r",
".zzzh0a1b2b3a4b5a6m7b8a9zzzk8a7a6a5a4a3a2a1a0a.r",
".zzzi0a1b2a3b4a5m6b7a8a9zzzk8a7a6a5a4a3a2a1a0a.r",
".zzzj0a1a2b3a4a5b4j5b6a7a8a9zzzk8a7a6a5a4a3a2a1a0a.r",
".zzzj0a1b2a3a4d3h4b5a6a7a8a9zzzk8a7a6a5a4a3a2a1b0a.q",
".zzzk0a1a2a3f2f3b4a5a6a7a8a9zzzk8a7a6a5a4a3a2b1a0a.q",
".zzzk0a1a2d3b2b1d2b3a4a5a6a7a8a9zp8t9za8a7a6a5a4a3b2a1a0a.q",
".zzzk0a1d2d1b0b1b2a3a4a5a6a7a8a9zo8b7r8b9z8a7a6a5a4a3b2a1a0a.q",
".zzzj0e1c2a1b0a.b0a1a2a3a4a5a6a7a8a9zo8a7b6p7b8a9z8a7a6a5a4a3a2b1a0a.q",
".zzzo0b1c0a.b0a1b2a3a4a5a6a7a8a9zo8a7a6b5n6b7a8a9y8b7a6a5a4a3a2a1b0a.q",
".zzzq0a1c0b1b2b3a4a5a6a7a8a9zo8a7a6a5b4l5b6a7a8a9y8a7b6a5a4a3a2a1a0a.r",
".zzzr0a1e2b3b4a5a6a7a8a9zo8a7a6a5a4b3j4b5a6a7a8a9y8a7a6b5a4a3a2a1a0a.r",
".zzzr0a1a2e3b4b5a6a7a8a9zo8a7a6a5a4a3b2h3b4a5a6a7a8a9y8a7a6a5b4a3a2a1a0a.r",
".zzzr0a1a2a3e4b5b6a7a8a9zo8a7a6a5a4a3a2b1f2b3a4a5a6a7a8a9y8a7a6a5a4b3a2a1a0a.r",
".zzzq0a1b2a3a4e5b6b7a8a9zo8a7a6a5a4a3a2a1b0d1b2a3a4a5a6a7a8a9x8b7a6a5a4a3b2a1a0a.r",
".zzzq0a1a2b3a4b5d6b7b8a9zo8a7a6a5a4a3a2a1a0a.d0a1a2a3a4a5a6a7a8a9x8a7b6a5a4a3a2b1a0a.r",
".zzzp0a1b2a3c4b5a6c7b8b9zo8a7a6a5a4a3a2a1a0a.d0a1a2a3a4a5a6a7a8a9x8a7a6b5a4a3a2a1b0a.r",
".zzzp0a1a2d3b4a5b6a7b8b9zp8a7a6a5a4a3a2a1a0a.d0a1a2a3a4a5a6a7a8a9w8b7a6a5b4a3a2a1a0a.s",
".zzzp0a1d2b3a4b5a6a7a8b9zq8a7a6a5a4a3a2a1a0a.d0a1a2a3a4a5a6a7a8a9w8a7b6a5a4b3a2a1a0a.s",
".zzzq0c1b2a3b4a5a6a7a8a9zr8a7a6a5a4a3a2a1a0a.d0a1a2a3a4a5a6a7a8a9w8a7a6b5a4a3b2a1a0a.s",
".zzzq0a.b0a1a2b3a4a5a6a7a8a9zr8a7a6a5a4a3a2a1a0a.d0a1a2a3a4a5a6a7a8a9v8b7a6a5b4a3a2b1a0a.s",
".zzzt0a1b2a3a4a5a6a7a8a9zr8a7a6a5a4a3a2a1a0a.d0a1a2a3a4a5a6a7a8a9v8a7b6a5a4b3a2a1b0a.s",
".zzzu0a1a2a3a4a5a6a7a8a9zr8a7a6a5a4a3a2a1a0a.d0a1a2a3a4a5a6a7a8a9v8a7a6b5a4a3b2a1a0a.t",
".zzzt0a1b2a3a4a5a6a7a8a9zr8a7a6a5a4a3a2a1a0a.d0a1a2a3a4a5a6a7a8a9v8a7a6a5b4a3a2b1a0a.t",
".zzzq0c1b2b3a4a5a6a7a8a9zr8a7a6a5a4a3a2a1a0a.d0a1a2a3a4a5a6a7a8a9v8a7a6a5a4b3a2a1b0a.t",
".zzzp0a1d2b3b4a5a6a7a8a9zr8a7a6a5a4a3a2a1a0a.d0a1a2a3a4a5a6a7a8a9v8a7a6a5a4a3b2a1a0a.u",
".zzzq0a1b2b3b4b5a6a7a8a9zr8a7a6a5a4a3a2a1a0a.d0a1a2a3a4a5a6a7a8a9v8a7a6a5a4a3a2b1a0a.u",
".zzzq0b1b2a3a4b5b6a7a8b9zq8a7a6a5a4a3a2a1a0a.d0a1a2a3a4a5a6a7a8a9u8b7a6a5a4a3a2a1b0a.u",
".zzzs0a1a2a3a4a5b6b7b8b9zp8a7a6a5a4a3a2a1a0a.d0a1a2a3a4a5a6a7a8a9q8e7b6a5a4a3a2a1a0a.v",
".zzzs0a1a2a3a4a5a6d7b8a9zp8a7a6a5a4a3a2a1a0a.d0a1a2a3a4a5a6a7a8a9p8b7e6b5a4a3a2a1b0a.u",
".zzzs0a1a2a3a4a5d6b7a8b9zo8a7a6a5a4a3a2a1a0a.d0a1a2a3a4a5a6a7a8a9o8b7b6e5b4a3a2b1a0a.u",
".zzzs0a1a2a3a4d5b6a7b8b9zn8a7a6a5a4a3a2a1a0a.d0a1a2a3a4a5a6a7a8a9n8b7b6b5e4b3a2b1a0a.u",
".zzzs0a1a2a3d4b5a6b7b8r9w8a7a6a5a4a3a2a1a0a.d0a1a2a3a4a5a6a7a8a9k8d7b6b5b4e3b2a1b0a.u",
".zzzr0a1b2d3b4a5b6b7r8b9v8a7a6a5a4a3a2a1a0a.d0a1a2a3a4a5a6a7a8a9f8f7d6b5b4b3e2b1a0a.v",
".zzzr0a1e2b3a4b5b6b7a6o7b8f9q8a7a6a5a4a3a2a1a0a.d0a1a2a3a4a5a6a7a8a9e8b7f6d5b4b3b2e1b0a.v",
".zzzs0d1b2a3b4b5b6c5m6b7f8b9p8a7a6a5a4a3a2a1a0a.d0a1a2a3a4a5a6a7a8g7b6f5d4b3b2b1e0a.w",
".zzzw0a1a2b3b4b5b6a5b4k5b6f7b8d9m8a7a6a5a4a3a2a1a0a.d0a1a2a3a4a5a6a7i6b5f4d3b2b1b0d.x",
".zzzw0a1b2b3b4b5c4b3i4b5f6b7d8b9l8a7a6a5a4a3a2a1a0a.d0a1a2a3a4a5a6k5b4f3d2b1b0a.c0a.x",
".zzzx0a1b2b3b4e3b2g3b4f5b6d7b8b9h8d7a6a5a4a3a2a1a0a.d0a1a2a3a4a5m4b3f2d1b0a.zc",
"0zl.zzl0b1b2b3g2b1e2b3f4b5d6b7b8b9b8f7d6a5a4a3a2a1a0a.d0a1a2a3a4k5a4c3b2f1d0a.zd",
"0a1zj0a.zzn0a1b2d3a2d1b0c1b2f3b4d5b6b7b8d7f6d5a4a3a2a1a0a.d0a1a2a3k4c3c2b1f0c.ze",
"0a1a2zh1a0a.zzo0a1d2c1d0a.c0a1f2b3d4b5b6b7b8b7b6f5d4a3a2a1a0a.d0a1a2k3e2c1b0e.zh",
"0a1a2a3zf2a1a0a.zzp0c1e0c.e0e1b2d3b4b5b6b7d6b5f4d3a2a1a0a.d0a1a2b1h2d3a2b1c0a.zm",
"0a1a2a3a4zd3a2a1a0a.zzs0b1a0b.m0a1d2b3b4b5b6b7a6c5b4f3d2a1a0a.d0a1b2a1a0f1d2c1b0b.zn",
"0a1a2a3a4a5zb4a3a2a1a0a.zzu0a.o0d1b2b3b4b5b6c5c4b3f2d1a0a.e0a1c0b.d0c1b2a1b0a.zp",
"0a1a2a3a4a5a6z5a4a3a2a1a0a.zzzo0a1b2b3b4b5b6a5b4c3b2f1d0a.e0a1b0a.i0a1c0a.zq",
"0a1a2a3a4a5a6a7x6a5a4a3a2a1a0a.zzzp0a1b2b3b4b5c4b3c2b1f0c.d0b1b0a.k0c.zr",
"0a1a2a3a4a5a6a7a8v7a6a5a4a3a2a1a0a.zzzq0a1b2b3b4b5a4b3b2c1b0e.f0a1d0a.zzf",
"0a1a2a3a4a5a6a7a8a9t8a7a6a5a4a3a2a1a0a.zzzq0b1b2b3b4a5a4a3b2b1c0a.j0a1e0b.zze",
"0a1a2a3a4a5a6a7a8a9t8a7a6a5a4a3a2a1a0a.zzzs0a1b2b3a4a5a4a3a2b1b0b.j0a1a0e.zzg",
"0a1a2a3a4a5a6a7a8a9t8a7a6a5a4a3a2a1a0a.zzzt0a1b2a3a4c3a2a1b0a.k0c.zzl",
"0a1a2a3a4a5a6a7a8a9t8a7a6a5a4a3a2a1a0a.zzh0g.zf0a1a2a3b4a3b2a1a0a.zzza",
"0a1a2a3a4a5a6a7a8a9t8a7a6a5a4a3a2a1a0a.zzg0a1g0b.zd0a1a2b3c2b1a0a.zzza",
"0a1a2a3a4a5a6a7a8a9t8a7a6a5a4a3a2a1a0a.zzf0a1b2e1c0a.zc0a1b2b3b2a1b0a.zzza",
"0a1a2a3a4a5a6a7a8a9t8a7a6a5a4a3a2a1a0a.zzf0a1a2b3c2c1b0a.zc0a1b2a3a2b1a0a.zzzb",
"0a1a2a3a4a5a6a7a8a9t8a7a6a5a4a3a2a1a0a.zzf0a1b2a3a4a3c2b1b0a.zc0a1a2c1b0a.zzzb",
"0a1a2a3a4a5a6a7a8a9t8a7a6a5a4a3a2a1a0a.zzg0a1a2a3a4c3b2b1b0a.zb0a1b2b1a0a.zzzc",
"0a1a2a3a4a5a6a7a8a9t8a7a6a5a4a3a2a1a0a.zzg0a1a2a3a4a5a4b3b2b1a0a.zc0a1a2a1b0a.zzzc",
"0a1a2a3a4a5a6a7a8a9t8a7a6a5a4a3a2a1a0a.zzg0a1a2a3a4a5b4b3b2a1a0a.zc0a1a2a1a0a.zzzd",
"0a1a2a3a4a5a6a7a8a9t8a7a6a5a4a3a2a1a0a.zzg0a1a2a3a4a5c4b3a2a1a0a.zb0a1d0a.zzzd",
"0a1a2a3a4a5a6a7a8a9t8a7a6a5a4a3a2a1a0a.zzf0a1b2a3a4a5d4a3a2a1b0a.z0a1b2a1a0a.zzze",
"0a1a2a3a4a5a6a7a8a9t8a7a6a5a4a3a2a1a0a.zze0a1b2b3a4f3a2b1b0a.z0a1a2a1a0a.zzze",
"0a1a2a3a4a5a6a7a8a9t8a7a6a5a4a3a2a1a0a.zze0a1a2b3b4a3g2b1b0e.u0a1a2a1a0a.zzze",
"0a1a2a3a4a5a6a7a8a9t8a7a6a5a4a3a2a1a0a.zze0a1a2a3e2i1f0e.a0a.m0a1d0a.zzze",
"0a1a2a3a4a5a6a7a8a9t8a7a6a5a4a3a2a1a0a.zze0a1a2a3c2c1e2h1e0a.a0b.l0a1c0a.zzzf",
"0a1a2a3a4a5a6a7a8a9t8a7a6a5a4a3a2a1a0a.zze0a1a2a3b2b1c0c1b2a3e2e1b0b1a0a.k0a1b0a.zzzg",
"0a1a2a3a4a5a6a7a8a9t8a7a6a5a4a3a2a1a0a.zze0a1a2a3a2b1b0b.c0a1a2b3a4b3e2b1e0a.i0a1c0a.zzzg",
"0a1a2a3a4a5a6a7a8a9t8a7a6a5a4a3a2a1a0a.zzd0a1b2c1b0a.e0a1b2a3a4f3b2e1b0b.b0e1c0a.zzzh",
"0a1a2a3a4a5a6a7a8a9t8a7a6a5a4a3a2a1a0a.zzd0a1a2c1b0a.g0a1a2a3b4a5c4b3e2b1c0b1g0a.zzzi",
"0a1a2a3a4a5a6a7a8a9t8a7a6a5a4a3a2a1a0a.zzd0a1a2c1a0a.h0a1a2b3a4a5a6a5b4e3b2c1d2d1b0a.zzzi",
"0a1a2a3a4a5a6a7a8a9t8a7a6a5a4a3a2a1a0a.zzd0a1b2a1b0a.h0a1b2a3a4a5a6b5e4b3c2f3b2a1a0a.zzzj",
"0a1a2a3a4a5a6a7a8a9t8a7a6a5a4a3a2a1a0a.zze0a1a2a1a0a.j0a1a2a3a4a5i4c3b2e3b2a1a0a.zzzj",
"0a1a2a3a4a5a6a7a8a9t8a7a6a5a4a3a2a1a0a.zze0a1c0a.i0a1b2a3a4a5b4i3b2b1c2d1a0a.zzzj",
"0a1a2a3a4a5a6a7a8a9t8a7a6a5a4a3a2a1a0a.zze0a1b0a.i0a1b2b3a4d3i2b1b0a1b2b1b0a.zzzj",
"0a1a2a3a4a5a6a7a8a9t8a7a6a5a4a3a2a1a0a.zze0a1c0a.h0a1a2b3g2i1b0a.a0a1a2b1a0a.zzzk",
"0a1a2a3a4a5a6a7a8a9t8a7a6a5a4a3a2a1a0a.zze0a1c0a.g0a1b2j1g2a1a0a.b0a1d0a.zzzk",
"0a1a2a3a4a5a6a7a8a9t8a7a6a5a4a3a2a1a0a.zze0a1b0a.g0a1n0b1b0a1c0a.c0e.zzzk",
"0a1a2a3a4a5a6a7a8a9t8a7a6a5a4a3a2a1a0a.zze0a1b0a.g0a1c0k.b0b.a0a1c0a.b0a.zzzo",
"0a1a2a3a4a5a6a7a8a9t8a7a6a5a4a3a2a1a0a.zzd0a1c0a.f0a1c0a.q0c.zzzs",
"0a1a2a3a4a5a6a7a8a9t8a7a6a5a4a3a2a1a0a.zzd0a1a2a1b0a.c0b1c0a.zzzzn",
"0a1a2a3a4a5a6a7a8a9t8a7a6a5a4a3a2a1a0a.zzd0a1a2b1b0c1e0a.zzzzn",
"0a1a2a3a4a5a6a7a8a9t8a7a6a5a4a3a2a1a0a.zzc0a1b2c1e2b1a0a.zzzzo",
"0a1a2a3a4a5a6a7a8a9t8a7a6a5a4a3a2a1a0a.zzc0a1a2b3a2h1a0a.zzzzo",
"0a1a2a3a4a5a6a7a8a9t8a7a6a5a4a3a2a1a0a.zzc0a1a2a3h2a1b0a.zzzzo",
"0a1a2a3a4a5a6a7a8a9t8a7a6a5a4a3a2a1a0a.zzb0a1b2a3h2a1a0a.zzzzp",
"0a1a2a3a4a5a6a7a8a9t8a7a6a5a4a3a2a1a0a.zza0a1b2b3b2g1a0a.zzzzp",
"0a1a2a3a4a5a6a7a8a9t8a7a6a5a4a3a2a1a0a.zz0a1b2b3b2b1g0a.zzzzp",
"0a1a2a3a4a5a6a7a8a9t8a7a6a5a4a3a2a1a0a.zq0i1b2b3b2b1b0e1a0a.zzzzp",
"0a1a2a3a4a5a6a7a8a9t8a7a6a5a4a3a2a1a0a.zo0b1j2b3b2b1b0a.e0a.zzzzq",
"0a1a2a3a4a5a6a7a8a9t8a7a6a5a4a3a2a1a0a.zn0a1c2j3b2b1b0a.zzzzx",
"0a1a2a3a4a5a6a7a8a9t8a7a6a5a4a3a2a1a0a.zm0a1b2c3i2c1b0a.zzzzy",
"0a1a2a3a4a5a6a7a8a9t8a7a6a5a4a3a2a1a0a.zl0a1b2b3c4b3b2e1c0a.zzzzz",
"0a1a2a3a4a5a6a7a8a9t8a7a6a5a4a3a2a1a0a.zl0a1a2b3b4b3c2b1e0b.zzzzza",
"0a1a2a3a4a5a6a7a8a9t8a7a6a5a4a3a2a1a0a.zk0a1b2a3b4b3b2c1b0d.zzzzzc",
"0a1a2a3a4a5a6a7a8v7a6a5a4a3a2a1a0a.zk0a1a2b3a4b3b2b1c0a.zzzzzg",
"0a1a2a3a4a5a6a7x6a5a4a3a2a1a0a.zj0a1b2a3b4b3a2b1b0b.zzzzzh",
"0a1a2a3a4a5a6z5a4a3a2a1a0a.zk0a1a2a3b4a3b2a1b0a.zzzzzj",
"0a1a2a3a4a5zb4a3a2a1a0a.zk0a1a2b3c2b1a0a.zzzzzk",
"0a1a2a3a4zd3a2a1a0a.zk0a1b2a3b2b1c0a.zzzzzj",
"0a1a2a3zf2a1a0a.zl0a1a2a3a2b1b0b.zzzzzk",
"0a1a2zh1a0a.zl0a1a2c1b0a.zzzzzm",
"0a1zj0a.zk0a1b2b1b0a.zzzzzn",
"0zj1b0a.zi0a1f0a.zzzzzo",
".zj0a1b0a.zf0b1c0d.zzzzzp",
".zj0a1c0b.t0e.b0c1b0c.zzzzzt",
".zj0a1e0a.m0f1e0b1a0d.zzzzzw",
".zj0b1b2a1b0a.i0c1g2c1c0a.zzzzzza",
".zl0a1b2a1b0i1d2e1f0b.zzzzzza",
".zm0a1w0e.zzzzzzc",
".zn0c1c0q.zzzzzzh",
".zq0c.zzzzzzy",
".zzzzzzzzs",
".zzzzzzzzs",
}
-- The two narrow passages, measured in 0.75 m steps: the middle of the water, point by point.
local LANES = {
    { { 284.2, 128.2 }, { 288.0, 126.8 }, { 291.8, 123.7 }, { 294.5, 120.8 }, { 296.4, 117.0 }, { 297.1, 112.5 }, { 298.5, 108.8 }, { 299.4, 104.2 }, { 302.2, 101.2 } },
    { { 386.2, -99.0 }, { 387.1, -102.0 }, { 388.6, -105.0 }, { 389.6, -108.0 }, { 392.2, -110.7 }, { 395.2, -113.0 }, { 398.2, -115.2 }, { 401.2, -116.8 }, { 404.2, -118.3 }, { 406.5, -120.8 }, { 407.2, -123.8 }, { 407.2, -126.8 }, { 407.2, -129.8 }, { 407.2, -132.8 } },
}
local g, W, H   -- g[j * W + i] = clearance, nil = land
local function load_map()
    if g then return end
    g, H = {}, #PACK
    for j, s in ipairs(PACK) do
        local i = 0
        for ch, n in s:gmatch("([%.%d])(%l+)") do
            local c = 0
            for k = 1, #n do c = c + n:byte(k) - 96 end
            i = i + c
        end
        W = i
    end
    for j, s in ipairs(PACK) do
        local i = 0
        for ch, n in s:gmatch("([%.%d])(%l+)") do
            local v, c = tonumber(ch), 0
            for k = 1, #n do c = c + n:byte(k) - 96 end
            if v then for k = i, i + c - 1 do g[(j - 1) * W + k] = v end end
            i = i + c
        end
    end
end
local function cell(x, z) return math.floor(x / C + 0.5) - X0, math.floor(z / C + 0.5) - Z0 end
local function at(x, z)
    local i, j = cell(x, z)
    if i < 0 or j < 0 or i >= W or j >= H then return nil end
    return g[j * W + i]
end
-- clearance at a point, nil on land
function L.clearance(x, z) load_map() return at(x, z) end
-- is the straight line water all the way, at least `need` cells from the shore (the first and last 4 m: any water)?
function L.los(ax, az, bx, bz, need)
    load_map()
    local d = math.sqrt((bx - ax) ^ 2 + (bz - az) ^ 2)
    for t = 0, d, 0.5 do
        local f = d > 0 and t / d or 0
        local v = at(ax + (bx - ax) * f, az + (bz - az) * f)
        if not v or v < (need or 0) and t > 4 and d - t > 4 then return false end
    end
    return true
end
local function nearest(x, z, r)
    local ci, cj = cell(x, z)
    local best, bd
    for j = math.max(0, cj - r), math.min(H - 1, cj + r) do
        for i = math.max(0, ci - r), math.min(W - 1, ci + r) do
            if g[j * W + i] then
                local d = ((i + X0) * C - x) ^ 2 + ((j + Z0) * C - z) ^ 2
                if not bd or d < bd then best, bd = j * W + i, d end
            end
        end
    end
    return best
end
local N8 = { { 1, 0, 1 }, { -1, 0, 1 }, { 0, 1, 1 }, { 0, -1, 1 }, { 1, 1, 1.414 }, { 1, -1, 1.414 }, { -1, 1, 1.414 }, { -1, -1, 1.414 } }
local EXTRA = { [0] = 12, 5, 2, 1, 0.4 }   -- keep away from the shore

-- Route from the boat to a landing: { pts =, reached = true, left = meters }, or nil (not on this lake).
-- rest() is called now and then (a coroutine yields there). bad(x, z) = the boat got stuck there.
function L.plan(from, goal, rest, bad)
    if math.abs((from.y or -8) + 8) > 2 then return nil end
    load_map()
    local s, t = nearest(from.x, from.z, 4), nearest(goal.x, goal.z, 5)
    if not s or not t then return nil end
    local ti, tj = t % W, t // W
    local cost, came, closed = { [s] = 0 }, {}, {}
    local hk, hv, n = { 0 }, { s }, 1
    local function push(f, v)
        n = n + 1
        local i = n
        while i > 1 and hk[i // 2] > f do hk[i], hv[i] = hk[i // 2], hv[i // 2] i = i // 2 end
        hk[i], hv[i] = f, v
    end
    local function pop()
        local v, f, w = hv[1], hk[n], hv[n]
        n = n - 1
        local i = 1
        while i * 2 <= n do
            local k = i * 2
            if k < n and hk[k + 1] < hk[k] then k = k + 1 end
            if hk[k] >= f then break end
            hk[i], hv[i] = hk[k], hv[k]
            i = k
        end
        hk[i], hv[i] = f, w
        return v
    end
    local work = 0
    while n > 0 do
        local u = pop()
        if u == t then break end
        if not closed[u] then
            closed[u] = true
            work = work + 1
            if rest and work % 1200 == 0 then rest() end
            local ui, uj = u % W, u // W
            for _, o in ipairs(N8) do
                local i, j = ui + o[1], uj + o[2]
                if i >= 0 and j >= 0 and i < W and j < H then
                    local v = j * W + i
                    local c = g[v]
                    if c and not closed[v] and (o[1] == 0 or o[2] == 0 or g[uj * W + i] and g[j * W + ui]) then
                        local e = EXTRA[c] or 0
                        if bad and bad((i + X0) * C, (j + Z0) * C) then e = e + 15 end
                        local k = cost[u] + o[3] * (1 + e)
                        if not cost[v] or k < cost[v] then
                            cost[v], came[v] = k, u
                            push(k + math.sqrt((i - ti) ^ 2 + (j - tj) ^ 2), v)
                        end
                    end
                end
            end
        end
    end
    if not cost[t] then return nil end
    local p, u = {}, t
    while u do table.insert(p, 1, { x = (u % W + X0) * C, y = from.y, z = (u // W + Z0) * C, c = g[u] }) u = came[u] end
    -- a part of the way in a narrow passage: its middle line instead
    for _, lane in ipairs(LANES) do
        local fi, fk, li, lk
        for i, q in ipairs(p) do
            local bk, bd
            for k, w in ipairs(lane) do
                local d = (w[1] - q.x) ^ 2 + (w[2] - q.z) ^ 2
                if d < 20 and (not bd or d < bd) then bk, bd = k, d end
            end
            if bk then
                if not fi then fi, fk = i, bk end
                li, lk = i, bk
            end
        end
        if fi and fk ~= lk then
            local o = {}
            for i = 1, fi - 1 do o[#o + 1] = p[i] end
            for k = fk, lk, lk > fk and 1 or -1 do o[#o + 1] = { x = lane[k][1], y = from.y, z = lane[k][2], c = 0, lane = true } end
            for i = li + 1, #p do o[#o + 1] = p[i] end
            p = o
        end
    end
    -- only the turning points; a straight line may come a little nearer to the shore than the way itself
    local out = { { x = from.x, y = from.y, z = from.z } }
    if not p[1].lane and math.abs(p[1].x - from.x) + math.abs(p[1].z - from.z) > 3 then out[2] = { x = p[1].x, y = from.y, z = p[1].z } end   -- in the reeds: first to the water
    if p[1].lane then out[#out + 1] = p[1] end
    local i = 1
    while i < #p do
        local j, low = i + 1, 9
        if not p[j].lane then
            for k = i + 1, #p do
                if k - i > 3 then low = math.min(low, p[k - 3].c) end
                if L.los(p[i].x, p[i].z, p[k].x, p[k].z, math.min(low, 3)) then j = k end
                if k - i > 60 or p[k].lane then break end
            end
        end
        out[#out + 1] = { x = p[j].x, y = from.y, z = p[j].z, lane = p[j].lane }
        i = j
    end
    if #out == 1 then out[2] = { x = goal.x, y = from.y, z = goal.z } end
    return { pts = out, reached = true, left = math.sqrt((p[#p].x - goal.x) ^ 2 + (p[#p].z - goal.z) ^ 2), lake = true }
end

-- Is point w done, so that nx is next? In a passage only when the boat is there or past it, in open water
-- as soon as the way to nx is water.
function L.passed(pos, w, nx)
    local d = math.sqrt((w.x - pos.x) ^ 2 + (w.z - pos.z) ^ 2)
    if d < 1.5 then return true end
    if w.lane or nx.lane then
        return d < 5 and (pos.x - w.x) * (nx.x - w.x) + (pos.z - w.z) * (nx.z - w.z) > 0
    end
    return d < 12 and L.los(pos.x, pos.z, nx.x, nx.z, 1)
end

RE4Access.lake = L
return L
