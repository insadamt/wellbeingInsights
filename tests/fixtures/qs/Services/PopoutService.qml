// Dashboard dismissal contract for isolated daemon checks; depends only on QtQuick and never closes the live shell.
pragma Singleton
import QtQuick
QtObject {
    function closeDankDash() {}
}
