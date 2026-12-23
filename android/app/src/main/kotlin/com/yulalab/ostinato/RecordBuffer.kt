package com.yulalab.ostinato

/**
 * Size in bytes of the buffer in which Android keeps recorded sound (mono, 16 bit) until it is read.
 *
 * When it is full, Android throws sound away. Twice the minimum was 182 ms, too short for a busy
 * device. One second adds no delay: a read returns as soon as its own samples are there.
 */
internal fun recordBufferBytes(minBytes: Int, sampleRate: Int): Int =
  maxOf(minBytes * 2, sampleRate * 2)
