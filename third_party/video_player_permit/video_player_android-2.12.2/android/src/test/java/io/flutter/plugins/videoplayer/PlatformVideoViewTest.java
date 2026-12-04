// Copyright 2013 The Flutter Authors
// Use of this source code is governed by a BSD-style license that can be
// found in the LICENSE file.

package io.flutter.plugins.videoplayer;

import static org.junit.Assert.assertNotNull;
import static org.mockito.Mockito.*;

import android.content.Context;
import android.os.Build;
import android.view.Surface;
import android.view.SurfaceHolder;
import android.view.SurfaceView;
import android.view.View;
import androidx.media3.exoplayer.ExoPlayer;
import androidx.test.core.app.ApplicationProvider;
import io.flutter.plugins.videoplayer.platformview.PlatformVideoView;
import java.lang.reflect.Field;
import java.lang.reflect.Method;
import java.util.Objects;
import java.util.concurrent.atomic.AtomicBoolean;
import org.junit.Test;
import org.junit.runner.RunWith;
import org.robolectric.RobolectricTestRunner;
import org.robolectric.Shadows;
import org.robolectric.annotation.Config;
import org.robolectric.shadows.ShadowSurfaceView;

/** Unit tests for {@link PlatformVideoView}. */
@RunWith(RobolectricTestRunner.class)
public class PlatformVideoViewTest {

  @Test
  @Config(sdk = 34)
  public void surfaceCreatedBindsSurfaceWithoutSeekOutsideAndroid9() throws Exception {
    final Context context = ApplicationProvider.getApplicationContext();
    final ExoPlayer exoPlayer = mock(ExoPlayer.class);

    final PlatformVideoView view = new PlatformVideoView(context, mockedPlayer(exoPlayer));

    // Get the internal SurfaceView via reflection for testing.
    final Field field = PlatformVideoView.class.getDeclaredField("surfaceView");
    field.setAccessible(true);
    final SurfaceView surfaceView = (SurfaceView) field.get(view);

    // Bypass FakeSurfaceHolder to get the callback registered by PlatformVideoView
    ShadowSurfaceView shadowView = Shadows.shadowOf(surfaceView);
    Iterable<SurfaceHolder.Callback> callbacks = shadowView.getFakeSurfaceHolder().getCallbacks();
    assertNotNull("SurfaceCallbacks should not be null", callbacks);

    SurfaceHolder.Callback callback = callbacks.iterator().next();
    assertNotNull("Callback must exist", callback);

    Surface mockSurface = mock(Surface.class);
    when(mockSurface.isValid()).thenReturn(true);
    SurfaceHolder mockHolder = mock(SurfaceHolder.class);
    when(mockHolder.getSurface()).thenReturn(mockSurface);

    // Trigger manually
    callback.surfaceCreated(mockHolder);

    // Verify it used the manual surface mechanism instead of setVideoSurfaceView()
    verify(exoPlayer).setVideoSurface(mockSurface);
    verify(exoPlayer, never()).seekTo(anyLong());
  }

  @Test
  @Config(sdk = Build.VERSION_CODES.P)
  public void surfaceCreatedSeeksOnAndroid9() throws Exception {
    final Context context = ApplicationProvider.getApplicationContext();
    final ExoPlayer exoPlayer = mock(ExoPlayer.class);
    final PlatformVideoView view = new PlatformVideoView(context, mockedPlayer(exoPlayer));

    final Field field = PlatformVideoView.class.getDeclaredField("surfaceView");
    field.setAccessible(true);
    final SurfaceView surfaceView = (SurfaceView) field.get(view);

    ShadowSurfaceView shadowView = Shadows.shadowOf(surfaceView);
    Iterable<SurfaceHolder.Callback> callbacks = shadowView.getFakeSurfaceHolder().getCallbacks();
    assertNotNull("SurfaceCallbacks should not be null", callbacks);

    SurfaceHolder.Callback callback = callbacks.iterator().next();
    assertNotNull("Callback must exist", callback);

    Surface mockSurface = mock(Surface.class);
    when(mockSurface.isValid()).thenReturn(true);
    SurfaceHolder mockHolder = mock(SurfaceHolder.class);
    when(mockHolder.getSurface()).thenReturn(mockSurface);
    when(exoPlayer.getPlayWhenReady()).thenReturn(false);
    when(exoPlayer.getCurrentPosition()).thenReturn(0L);

    callback.surfaceCreated(mockHolder);

    verify(exoPlayer).setVideoSurface(mockSurface);
    verify(exoPlayer).seekTo(1);
  }

  @Test
  @Config(sdk = 34)
  public void rebindsSurfaceWhenVisibilityChangesToVisible() throws Exception {
    final Context context = ApplicationProvider.getApplicationContext();
    final ExoPlayer exoPlayer = mock(ExoPlayer.class);
    final PlatformVideoView view = new PlatformVideoView(context, mockedPlayer(exoPlayer));

    final Field field = PlatformVideoView.class.getDeclaredField("surfaceView");
    field.setAccessible(true);
    final SurfaceView surfaceView = spy((SurfaceView) Objects.requireNonNull(field.get(view)));
    when(surfaceView.isShown()).thenReturn(true);
    field.set(view, surfaceView); // Inject the spy back

    Surface mockSurface = mock(Surface.class);
    when(mockSurface.isValid()).thenReturn(true);
    SurfaceHolder mockHolder = mock(SurfaceHolder.class);
    when(mockHolder.getSurface()).thenReturn(mockSurface);
    when(surfaceView.getHolder()).thenReturn(mockHolder);

    // Trigger visibility changed
    Method method = View.class.getDeclaredMethod("onVisibilityChanged", View.class, int.class);
    method.setAccessible(true);
    method.invoke(surfaceView, surfaceView, View.VISIBLE);

    verify(exoPlayer).setVideoSurface(mockSurface);
    verify(exoPlayer, never()).seekTo(anyLong());
  }

  @Test
  @Config(sdk = Build.VERSION_CODES.P)
  public void retainedHolderCallbackDoesNotTouchRevokedPlayerOrAnotherPlayer() throws Exception {
    final ExoPlayer oldExoPlayer = mock(ExoPlayer.class);
    final ExoPlayer nextExoPlayer = mock(ExoPlayer.class);
    final VideoPlayer oldPlayer = mockedPlayer(oldExoPlayer);
    final PlatformVideoView oldView =
        new PlatformVideoView(ApplicationProvider.getApplicationContext(), oldPlayer);
    final SurfaceHolder.Callback callback = callbackOf(oldView);
    final Surface surface = mock(Surface.class);
    when(surface.isValid()).thenReturn(true);
    final SurfaceHolder holder = mock(SurfaceHolder.class);
    when(holder.getSurface()).thenReturn(surface);
    installHolder(oldView, holder);

    when(oldPlayer.isRevoked()).thenReturn(true);
    callback.surfaceCreated(holder);
    callback.surfaceDestroyed(holder);
    oldView.dispose();

    verifyNoInteractions(oldExoPlayer, nextExoPlayer);
  }

  @Test
  @Config(sdk = 34)
  public void oldVisibilityCallbackCannotRebindAfterPlayerRevoke() throws Exception {
    final ExoPlayer oldExoPlayer = mock(ExoPlayer.class);
    final ExoPlayer nextExoPlayer = mock(ExoPlayer.class);
    final VideoPlayer oldPlayer = mockedPlayer(oldExoPlayer);
    final PlatformVideoView oldView =
        new PlatformVideoView(ApplicationProvider.getApplicationContext(), oldPlayer);
    final Field field = PlatformVideoView.class.getDeclaredField("surfaceView");
    field.setAccessible(true);
    final SurfaceView surfaceView = spy((SurfaceView) field.get(oldView));
    when(surfaceView.isShown()).thenReturn(true);
    field.set(oldView, surfaceView);
    final Surface surface = mock(Surface.class);
    when(surface.isValid()).thenReturn(true);
    final SurfaceHolder holder = mock(SurfaceHolder.class);
    when(holder.getSurface()).thenReturn(surface);
    when(surfaceView.getHolder()).thenReturn(holder);

    when(oldPlayer.isRevoked()).thenReturn(true);
    final Method method =
        View.class.getDeclaredMethod("onVisibilityChanged", View.class, int.class);
    method.setAccessible(true);
    method.invoke(surfaceView, surfaceView, View.VISIBLE);

    verifyNoInteractions(oldExoPlayer, nextExoPlayer);
  }

  @Test
  @Config(sdk = Build.VERSION_CODES.P)
  public void reentrantRevokeDuringSurfaceBindSkipsAndroid9Seek() throws Exception {
    final ExoPlayer exoPlayer = mock(ExoPlayer.class);
    final VideoPlayer player = mockedPlayer(exoPlayer);
    final AtomicBoolean revoked = new AtomicBoolean(false);
    when(player.isRevoked()).thenAnswer(invocation -> revoked.get());
    final PlatformVideoView view =
        new PlatformVideoView(ApplicationProvider.getApplicationContext(), player);
    final SurfaceHolder.Callback callback = callbackOf(view);
    final Surface surface = mock(Surface.class);
    when(surface.isValid()).thenReturn(true);
    final SurfaceHolder holder = mock(SurfaceHolder.class);
    when(holder.getSurface()).thenReturn(surface);
    doAnswer(
            invocation -> {
              revoked.set(true);
              return null;
            })
        .when(exoPlayer)
        .setVideoSurface(surface);

    callback.surfaceCreated(holder);

    verify(exoPlayer).setVideoSurface(surface);
    verify(exoPlayer, never()).getPlayWhenReady();
    verify(exoPlayer, never()).seekTo(anyLong());
  }

  @Test
  @Config(sdk = 34)
  public void revokeDuringSurfaceValidityCheckSkipsBind() throws Exception {
    final ExoPlayer exoPlayer = mock(ExoPlayer.class);
    final VideoPlayer player = mockedPlayer(exoPlayer);
    final AtomicBoolean revoked = new AtomicBoolean(false);
    when(player.isRevoked()).thenAnswer(invocation -> revoked.get());
    final PlatformVideoView view =
        new PlatformVideoView(ApplicationProvider.getApplicationContext(), player);
    final SurfaceHolder.Callback callback = callbackOf(view);
    final Surface surface = mock(Surface.class);
    when(surface.isValid())
        .thenAnswer(
            invocation -> {
              revoked.set(true);
              return true;
            });
    final SurfaceHolder holder = mock(SurfaceHolder.class);
    when(holder.getSurface()).thenReturn(surface);

    callback.surfaceCreated(holder);

    verifyNoInteractions(exoPlayer);
  }

  @Test
  @Config(sdk = 34)
  public void retainedCallbackIsInertAfterViewDispose() throws Exception {
    final ExoPlayer exoPlayer = mock(ExoPlayer.class);
    final PlatformVideoView view =
        new PlatformVideoView(
            ApplicationProvider.getApplicationContext(), mockedPlayer(exoPlayer));
    final SurfaceHolder.Callback callback = callbackOf(view);
    final Surface surface = mock(Surface.class);
    when(surface.isValid()).thenReturn(true);
    final SurfaceHolder holder = mock(SurfaceHolder.class);
    when(holder.getSurface()).thenReturn(surface);
    installHolder(view, holder);

    callback.surfaceCreated(holder);
    verify(exoPlayer).setVideoSurface(surface);
    clearInvocations(exoPlayer);
    view.dispose();
    verify(exoPlayer).clearVideoSurface(surface);
    clearInvocations(exoPlayer);
    callback.surfaceCreated(holder);
    callback.surfaceDestroyed(holder);

    verifyNoInteractions(exoPlayer);
  }

  @Test
  @Config(sdk = 34)
  public void failedCallbackRemovalLeavesViewInertAndRetries() throws Exception {
    final ExoPlayer exoPlayer = mock(ExoPlayer.class);
    final PlatformVideoView view =
        new PlatformVideoView(
            ApplicationProvider.getApplicationContext(), mockedPlayer(exoPlayer));
    final SurfaceHolder.Callback callback = callbackOf(view);
    final Field field = PlatformVideoView.class.getDeclaredField("surfaceView");
    field.setAccessible(true);
    final SurfaceView surfaceView = spy((SurfaceView) field.get(view));
    field.set(view, surfaceView);
    final SurfaceHolder holder = mock(SurfaceHolder.class);
    final Surface surface = mock(Surface.class);
    when(holder.getSurface()).thenReturn(surface);
    when(surfaceView.getHolder()).thenReturn(holder);
    doThrow(new IllegalStateException("unbind failed"))
        .doNothing()
        .when(holder)
        .removeCallback(callback);

    when(surface.isValid()).thenReturn(true);
    callback.surfaceCreated(holder);
    verify(exoPlayer).setVideoSurface(surface);
    clearInvocations(exoPlayer);
    try {
      view.dispose();
      throw new AssertionError("Expected callback removal failure");
    } catch (IllegalStateException expected) {
      // The tombstone must precede both cleanup attempts.
    }
    verify(exoPlayer).clearVideoSurface(surface);
    clearInvocations(exoPlayer);
    callback.surfaceCreated(holder);
    callback.surfaceDestroyed(holder);
    verifyNoInteractions(exoPlayer);
    verify(surface).release();

    view.dispose();
    verify(holder, times(2)).removeCallback(callback);
    verify(surface).release();
  }

  @Test
  @Config(sdk = 34)
  public void reentrantViewDisposeFailsClosedAndCanRetrySurfaceClear() throws Exception {
    final ExoPlayer exoPlayer = mock(ExoPlayer.class);
    final PlatformVideoView view =
        new PlatformVideoView(
            ApplicationProvider.getApplicationContext(), mockedPlayer(exoPlayer));
    final SurfaceHolder.Callback callback = callbackOf(view);
    final Surface surface = mock(Surface.class);
    when(surface.isValid()).thenReturn(true);
    final SurfaceHolder holder = mock(SurfaceHolder.class);
    when(holder.getSurface()).thenReturn(surface);
    installHolder(view, holder);
    callback.surfaceCreated(holder);
    clearInvocations(exoPlayer);
    doAnswer(
            invocation -> {
              view.dispose();
              return null;
            })
        .doNothing()
        .when(exoPlayer)
        .clearVideoSurface(surface);

    try {
      view.dispose();
      throw new AssertionError("Expected reentrant cleanup failure");
    } catch (IllegalStateException expected) {
      // The first clear failed before confirmation; the second attempt can retry it.
    }
    clearInvocations(exoPlayer);
    callback.surfaceCreated(holder);
    callback.surfaceDestroyed(holder);
    verifyNoInteractions(exoPlayer);

    view.dispose();
    verify(exoPlayer).clearVideoSurface(surface);
  }

  /**
   * Gives {@code view} a spied SurfaceView whose holder is {@code holder}. Robolectric's
   * FakeSurfaceHolder.getSurface() returns null (4.16 and 4.17 alike), and the view's dispose
   * path fails closed on a null surface on purpose, so a test that disposes the view must supply
   * a holder with a surface. Call callbackOf(view) first: it reads the original view's holder.
   */
  private static void installHolder(PlatformVideoView view, SurfaceHolder holder)
      throws Exception {
    final Field field = PlatformVideoView.class.getDeclaredField("surfaceView");
    field.setAccessible(true);
    final SurfaceView surfaceView = spy((SurfaceView) field.get(view));
    field.set(view, surfaceView);
    when(surfaceView.getHolder()).thenReturn(holder);
  }

  private static VideoPlayer mockedPlayer(ExoPlayer exoPlayer) {
    final VideoPlayer player = mock(VideoPlayer.class);
    when(player.getExoPlayer()).thenReturn(exoPlayer);
    return player;
  }

  private static SurfaceHolder.Callback callbackOf(PlatformVideoView view) throws Exception {
    final Field field = PlatformVideoView.class.getDeclaredField("surfaceView");
    field.setAccessible(true);
    final SurfaceView surfaceView = (SurfaceView) field.get(view);
    final ShadowSurfaceView shadowView = Shadows.shadowOf(surfaceView);
    final Iterable<SurfaceHolder.Callback> callbacks =
        shadowView.getFakeSurfaceHolder().getCallbacks();
    assertNotNull(callbacks);
    return callbacks.iterator().next();
  }
}
