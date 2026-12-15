package com.gooseco.zenblocks.game

import org.junit.Assert.assertEquals
import org.junit.Test

class SceneTest {
    @Test
    fun scenesChangeEveryFewLevelsAndLoop() {
        assertEquals(Scene.DAWN, Scene.forLevels(0))
        assertEquals(Scene.DAWN, Scene.forLevels(Scene.LEVELS_PER_SCENE - 1))
        assertEquals(Scene.RAIN, Scene.forLevels(Scene.LEVELS_PER_SCENE))
        assertEquals(Scene.DAWN, Scene.forLevels(Scene.LEVELS_PER_SCENE * Scene.entries.size))
    }

    @Test
    fun sceneColoursBlend() {
        val s = Scene.FOREST
        assertEquals(s.colors[0], s.colorAt(0f))
        assertEquals(s.colors[1], s.colorAt(1f / s.colors.size))
        assertEquals(s.colors[0], s.colorAt(1f))
    }
}
