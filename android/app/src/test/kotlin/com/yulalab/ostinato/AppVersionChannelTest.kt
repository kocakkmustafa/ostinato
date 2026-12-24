package com.yulalab.ostinato

import android.content.Context
import android.content.pm.PackageInfo
import android.content.pm.PackageManager
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test
import org.junit.runner.RunWith
import org.mockito.Mockito.mock
import org.mockito.Mockito.`when`
import org.robolectric.RobolectricTestRunner

@RunWith(RobolectricTestRunner::class)
class AppVersionChannelTest {
  private val packages = mock(PackageManager::class.java)
  private val context = mock(Context::class.java).also {
    `when`(it.packageManager).thenReturn(packages)
    `when`(it.packageName).thenReturn("com.yulalab.ostinato")
  }

  @Suppress("DEPRECATION")
  @Test fun `the installed package names the version`() {
    val info = PackageInfo().apply { versionName = "3.4.5"; versionCode = 67 }
    `when`(packages.getPackageInfo("com.yulalab.ostinato", 0)).thenReturn(info)
    assertEquals(mapOf("version" to "3.4.5", "build" to "67"), AppVersionChannel.read(context))
  }

  @Test fun `an unknown package gives no version`() {
    `when`(packages.getPackageInfo("com.yulalab.ostinato", 0))
      .thenThrow(PackageManager.NameNotFoundException())
    assertNull(AppVersionChannel.read(context))
  }
}
