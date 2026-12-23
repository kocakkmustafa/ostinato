package com.yulalab.ostinato

/** Size in bytes of the buffer in which Android keeps recorded sound (mono, 16 bit) until it is read. */
internal fun recordBufferBytes(minBytes: Int, sampleRate: Int): Int = minBytes * 2
