import android.content.Context;
import android.content.Intent;
import android.content.pm.ApplicationInfo;
import android.content.pm.PackageManager;
import android.content.pm.ResolveInfo;
import android.graphics.Bitmap;
import android.graphics.Canvas;
import android.graphics.drawable.BitmapDrawable;
import android.graphics.drawable.Drawable;
import android.os.Looper;

import java.io.File;
import java.io.FileOutputStream;
import java.io.FileWriter;
import java.io.PrintWriter;
import java.util.ArrayList;
import java.util.HashSet;
import java.util.List;
import java.util.Set;

/**
 * Headless helper for AfterHours WebUI.
 *
 *   AppCatalog list                         → pkg\\tlabel\\tsystem (0|1) for all launchable
 *   AppCatalog icons <outdir> [--force]     → PNGs; skips existing unless --force; writes progress
 *   AppCatalog refresh <dataDir> [--force]  → list→catalog.tsv + icons + catalog.meta
 *   AppCatalog label <pkg>
 */
public class AppCatalog {
    private static final int ICON_SIZE = 96;
    private static final String PROGRESS = "catalog.progress";
    private static final String META = "catalog.meta";
    private static final String TSV = "catalog.tsv";

    public static void main(String[] args) {
        if (args.length < 1) {
            System.err.println("usage: AppCatalog list|icons <outdir> [--force]|refresh <dataDir> [--force]|label <pkg>");
            System.exit(2);
        }
        try {
            Looper.prepareMainLooper();
        } catch (Throwable ignored) {
        }

        Context ctx;
        try {
            ctx = createContext();
        } catch (Throwable t) {
            System.err.println("context failed: " + t);
            System.exit(1);
            return;
        }
        PackageManager pm = ctx.getPackageManager();
        String cmd = args[0];
        try {
            if ("list".equals(cmd)) {
                for (AppRow row : collectLaunchable(pm)) {
                    System.out.println(row.pkg + "\t" + row.label + "\t" + (row.system ? "1" : "0"));
                }
            } else if ("icons".equals(cmd)) {
                if (args.length < 2) {
                    System.err.println("usage: AppCatalog icons <outdir> [--force]");
                    System.exit(2);
                }
                boolean force = hasFlag(args, "--force");
                File outDir = new File(args[1]);
                File progressParent = outDir.getParentFile() != null ? outDir.getParentFile() : outDir;
                writeIcons(pm, outDir, new File(progressParent, PROGRESS), force);
            } else if ("refresh".equals(cmd)) {
                if (args.length < 2) {
                    System.err.println("usage: AppCatalog refresh <dataDir> [--force]");
                    System.exit(2);
                }
                boolean force = hasFlag(args, "--force");
                refresh(pm, new File(args[1]), force);
            } else if ("label".equals(cmd)) {
                if (args.length < 2) {
                    System.err.println("usage: AppCatalog label <pkg>");
                    System.exit(2);
                }
                System.out.println(labelFor(pm, args[1]));
            } else {
                System.err.println("unknown command: " + cmd);
                System.exit(2);
            }
        } catch (Throwable t) {
            System.err.println("error: " + t);
            t.printStackTrace(System.err);
            System.exit(1);
        }
    }

    private static boolean hasFlag(String[] args, String flag) {
        for (String a : args) {
            if (flag.equals(a)) return true;
        }
        return false;
    }

    private static Context createContext() throws Exception {
        Class<?> at = Class.forName("android.app.ActivityThread");
        Object thread = at.getMethod("systemMain").invoke(null);
        return (Context) at.getMethod("getSystemContext").invoke(thread);
    }

    private static final class AppRow {
        final String pkg;
        final String label;
        final boolean system;

        AppRow(String pkg, String label, boolean system) {
            this.pkg = pkg;
            this.label = label;
            this.system = system;
        }
    }

    private static List<AppRow> collectLaunchable(PackageManager pm) {
        Intent intent = new Intent(Intent.ACTION_MAIN);
        intent.addCategory(Intent.CATEGORY_LAUNCHER);
        List<ResolveInfo> infos = pm.queryIntentActivities(intent, 0);
        Set<String> seen = new HashSet<>();
        List<AppRow> rows = new ArrayList<>();
        for (ResolveInfo ri : infos) {
            if (ri.activityInfo == null || ri.activityInfo.packageName == null) {
                continue;
            }
            String pkg = ri.activityInfo.packageName;
            if (!seen.add(pkg)) {
                continue;
            }
            boolean system = false;
            try {
                ApplicationInfo ai = pm.getApplicationInfo(pkg, 0);
                system = (ai.flags & ApplicationInfo.FLAG_SYSTEM) != 0
                        && (ai.flags & ApplicationInfo.FLAG_UPDATED_SYSTEM_APP) == 0;
            } catch (PackageManager.NameNotFoundException e) {
                continue;
            }
            String label = labelFor(pm, pkg).replace('\t', ' ').replace('\n', ' ');
            rows.add(new AppRow(pkg, label, system));
        }
        return rows;
    }

    private static String labelFor(PackageManager pm, String pkg) {
        try {
            ApplicationInfo ai = pm.getApplicationInfo(pkg, 0);
            CharSequence label = pm.getApplicationLabel(ai);
            if (label != null && label.length() > 0) {
                return label.toString();
            }
        } catch (Throwable ignored) {
        }
        return pkg;
    }

    private static void refresh(PackageManager pm, File dataDir, boolean force) throws Exception {
        if (!dataDir.exists() && !dataDir.mkdirs()) {
            throw new IllegalStateException("cannot mkdir " + dataDir);
        }
        File progress = new File(dataDir, PROGRESS);
        writeProgress(progress, "list", 0, 0, "Scanning apps…");
        List<AppRow> rows = collectLaunchable(pm);
        File tsv = new File(dataDir, TSV);
        PrintWriter pw = new PrintWriter(new FileWriter(tsv));
        try {
            for (AppRow row : rows) {
                pw.println(row.pkg + "\t" + row.label + "\t" + (row.system ? "1" : "0"));
            }
        } finally {
            pw.close();
        }
        File icons = new File(dataDir, "icons");
        writeIcons(pm, icons, progress, force);
        int installCount = 0;
        try {
            installCount = pm.getInstalledApplications(0).size();
        } catch (Throwable ignored) {
        }
        writeMeta(new File(dataDir, META), rows.size(), installCount, true);
        clearProgress(progress);
        System.out.println("refresh ok packages=" + rows.size());
    }

    private static void writeIcons(PackageManager pm, File outDir, File progressFile, boolean force) {
        if (!outDir.exists() && !outDir.mkdirs()) {
            System.err.println("cannot mkdir " + outDir);
            System.exit(1);
        }
        List<AppRow> rows = collectLaunchable(pm);
        int total = rows.size();
        int written = 0;
        int skipped = 0;
        int i = 0;
        writeProgress(progressFile, "icons", 0, total, "Caching icons…");
        for (AppRow row : rows) {
            i++;
            File out = new File(outDir, row.pkg + ".png");
            if (!force && out.isFile() && out.length() > 0) {
                skipped++;
                if (i % 10 == 0 || i == total) {
                    writeProgress(progressFile, "icons", i, total, "Caching icons…");
                }
                continue;
            }
            try {
                ApplicationInfo ai = pm.getApplicationInfo(row.pkg, 0);
                Drawable d = pm.getApplicationIcon(ai);
                Bitmap bmp = drawableToBitmap(d, ICON_SIZE);
                FileOutputStream fos = new FileOutputStream(out);
                try {
                    bmp.compress(Bitmap.CompressFormat.PNG, 100, fos);
                } finally {
                    fos.close();
                }
                written++;
            } catch (Throwable t) {
                System.err.println("icon fail " + row.pkg + ": " + t.getMessage());
            }
            if (i % 5 == 0 || i == total) {
                writeProgress(progressFile, "icons", i, total, "Caching icons…");
            }
        }
        writeProgress(progressFile, "icons", total, total, "Icons done");
        System.out.println("icons written=" + written + " skipped=" + skipped + " total=" + total);
    }

    private static void writeProgress(File file, String phase, int current, int total, String message) {
        try {
            PrintWriter pw = new PrintWriter(new FileWriter(file));
            try {
                pw.println("phase=" + phase);
                pw.println("current=" + current);
                pw.println("total=" + total);
                pw.println("message=" + message);
            } finally {
                pw.close();
            }
        } catch (Throwable ignored) {
        }
    }

    private static void clearProgress(File file) {
        try {
            if (file != null && file.exists()) {
                // leave a done marker briefly; WebUI clears display when missing/idle
                writeProgress(file, "idle", 0, 0, "");
                file.delete();
            }
        } catch (Throwable ignored) {
        }
    }

    private static void writeMeta(File file, int pkgCount, int installCount, boolean iconsDone) {
        try {
            PrintWriter pw = new PrintWriter(new FileWriter(file));
            try {
                pw.println("pkg_count=" + pkgCount);
                pw.println("install_count=" + installCount);
                pw.println("built_at=" + System.currentTimeMillis());
                pw.println("icons_done=" + (iconsDone ? "1" : "0"));
            } finally {
                pw.close();
            }
        } catch (Throwable t) {
            System.err.println("meta fail: " + t.getMessage());
        }
    }

    private static Bitmap drawableToBitmap(Drawable drawable, int size) {
        if (drawable instanceof BitmapDrawable) {
            Bitmap b = ((BitmapDrawable) drawable).getBitmap();
            if (b != null) {
                return Bitmap.createScaledBitmap(b, size, size, true);
            }
        }
        Bitmap bitmap = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888);
        Canvas canvas = new Canvas(bitmap);
        drawable.setBounds(0, 0, size, size);
        drawable.draw(canvas);
        return bitmap;
    }
}
