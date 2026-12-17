package com.neistadt.pixelrpg.core.game

/** Anything that can bump into things: a circle with a position, velocity and mass. */
interface Body {
    var x: Float
    var y: Float
    var vx: Float
    var vy: Float

    /** 1 / mass. 0 means immovable (infinite mass). */
    val invMass: Float
    val radius: Float
}

/**
 * Momentum-conserving bumps between two circles.
 *
 * Along the line between them, the bodies trade momentum like billiard balls:
 *   j = -(1 + restitution) * closingSpeed / (1/massA + 1/massB)
 *   A gains j / massA, B loses j / massB.
 * So the heavier body barely moves and the lighter one is thrown back. If B is immovable
 * (1/mass = 0), A takes all of it and rebounds; restitution sets how bouncy that is.
 */
object Collisions {

    /**
     * Applies the bump impulse. [nx],[ny] is the unit normal pointing from [b] to [a].
     * Returns the impulse size (0 if they were already separating).
     */
    fun resolve(a: Body, b: Body, nx: Float, ny: Float, restitution: Float): Float {
        val closing = (a.vx - b.vx) * nx + (a.vy - b.vy) * ny
        if (closing >= 0f) return 0f
        val totalInv = a.invMass + b.invMass
        if (totalInv <= 0f) return 0f
        val j = -(1f + restitution) * closing / totalInv
        a.vx += j * a.invMass * nx
        a.vy += j * a.invMass * ny
        b.vx -= j * b.invMass * nx
        b.vy -= j * b.invMass * ny
        return j
    }

    /**
     * How much of an overlap each body should move to separate, split by inverse mass.
     * Returns (shareForA, shareForB) as fractions of the overlap.
     */
    fun separationShares(a: Body, b: Body): Pair<Float, Float> {
        val totalInv = a.invMass + b.invMass
        if (totalInv <= 0f) return 0f to 0f
        return a.invMass / totalInv to b.invMass / totalInv
    }
}
