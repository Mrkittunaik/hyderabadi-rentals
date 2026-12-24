package com.hyderabadirentals.hyderabadi_rentals

import android.app.Activity
import android.content.Intent
import android.os.Bundle

/** Closes the payment page and shows the app again, where it was. */
class PayReturn : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        home(this)
        finish()
    }

    companion object {
        fun home(a: Activity) = a.startActivity(Intent(a, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP))
    }
}
