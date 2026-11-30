using System;
using System.Runtime.InteropServices;
using Accessibility;

public static class SmartImportWindowsAccessibility
{
    private const uint ClientObjectId = unchecked((uint)-4);
    private const int PushButton = 0x2b;
    private const int Unavailable = 1;
    private static readonly Guid AccessibleId = new Guid("618736e0-3c3d-11cf-810c-00aa00389b71");

    [DllImport("user32.dll")]
    private static extern uint GetWindowThreadProcessId(IntPtr window, out uint process);

    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    private static extern IntPtr FindWindowEx(IntPtr parent, IntPtr after, string className, string title);

    [DllImport("oleacc.dll")]
    private static extern int AccessibleObjectFromWindow(
        IntPtr window, uint objectId, ref Guid iid,
        [MarshalAs(UnmanagedType.Interface)] out IAccessible accessible);

    [DllImport("oleacc.dll")]
    private static extern int AccessibleChildren(
        IAccessible parent, int start, int count,
        [Out, MarshalAs(UnmanagedType.LPArray, ArraySubType = UnmanagedType.Struct)] object[] children,
        out int obtained);

    public static bool HasLabel(IntPtr window, uint process, string name)
    {
        return Find(window, process, (node, child) => Match(node, child, name, false));
    }

    public static bool InvokeButton(IntPtr window, uint process, string name)
    {
        return Find(window, process, (node, child) => Match(node, child, name, true));
    }

    public static void Describe(IntPtr window, uint process)
    {
        int count = 0;
        Find(window, process, (node, child) => {
            var label = node.get_accName(child);
            if (!String.IsNullOrEmpty(label))
            {
                Console.WriteLine(label.Substring(0, Math.Min(label.Length, 220)));
                count++;
            }
            return count >= 24;
        });
    }

    private static bool Find(IntPtr window, uint process, Func<IAccessible, object, bool> match)
    {
        var view = FindWindowEx(window, IntPtr.Zero, "FLUTTERVIEW", null);
        uint owner;
        if (view == IntPtr.Zero || GetWindowThreadProcessId(view, out owner) == 0 || owner != process)
            return false;

        var iid = AccessibleId;
        IAccessible root;
        if (AccessibleObjectFromWindow(view, ClientObjectId, ref iid, out root) != 0 || root == null)
            return false;

        int remaining = 1024;
        return Visit(root, match, 0, ref remaining);
    }

    private static bool Visit(IAccessible node, Func<IAccessible, object, bool> match, int depth, ref int remaining)
    {
        if (depth == 24 || remaining-- <= 0)
            return false;
        if (match(node, 0))
            return true;

        var children = new object[Math.Min(node.accChildCount, 256)];
        int obtained;
        if (children.Length == 0 || AccessibleChildren(node, 0, children.Length, children, out obtained) < 0)
            return false;
        for (int i = 0; i < obtained; i++)
        {
            var accessible = children[i] as IAccessible;
            if (accessible != null && Visit(accessible, match, depth + 1, ref remaining))
                return true;
            if (children[i] is int && match(node, children[i]))
                return true;
        }
        return false;
    }

    private static bool Match(IAccessible node, object child, string name, bool invoke)
    {
        if (!String.Equals(node.get_accName(child), name, StringComparison.Ordinal))
            return false;
        if (!invoke)
            return true;
        if (!Object.Equals(node.get_accRole(child), PushButton))
            return false;
        var state = node.get_accState(child);
        if (state is int && (((int)state & Unavailable) != 0))
            return false;
        node.accDoDefaultAction(child);
        return true;
    }
}
