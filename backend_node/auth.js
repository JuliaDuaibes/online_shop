const express = require("express");
const crypto = require("node:crypto");
const { promisify } = require("node:util");

const {
    IMAGE_CHUNK_BYTES,
    withTransaction
} = require("./database");
// Import authentication schemas
const {
    Credentials,
    Registration,
    User,
    ProfileEdit,
    Profile,
    PasswordChange,
    MAX_PROFILE_IMAGE_BYTES
} = require("./schemas/auth.schemas");


const router = express.Router();
const scrypt = promisify(crypto.scrypt);

// Constants
const SESSION_COOKIE = "online_shop_session";
const SESSION_DURATION = 7 * 24 * 60 * 60 * 1000;

const LOCAL_ORIGINS = [
    "http://localhost:8081",
    "http://127.0.0.1:8081"
];



// Derive a password key using scrypt
async function deriveKey(password, salt) {
    return scrypt(password, salt, 64, {
        N: 2 ** 15,
        r: 8,
        p: 3,
        maxmem: 64 * 1024 ** 2
    });
}

// Generate a SHA-256 digest of the token
function tokenDigest(token) {
    return crypto.createHash("sha256")
        .update(token)
        .digest();
}

// Hash the password using scrypt and a random salt
async function hashPassword(password) {
    const salt = crypto.randomBytes(16);
    const key = await deriveKey(password, salt);

    return `scrypt-v1$${salt.toString("hex")}$${key.toString("hex")}`;
}

//  MIDDLEWARE 

// Authenticate the current user
async function currentUser(req, res, next) {
    const token = req.cookies?.[SESSION_COOKIE];

    if (!token) {
        return res.status(401).json({
            detail: "Sign in required"
        });
    }

    try {
        const user = await withTransaction(async (connection) => {
            const rows = await connection.query(
                `SELECT users.id, users.email, users.role
                 FROM auth_sessions
                 JOIN users ON users.id = auth_sessions.user_id
                 WHERE token_hash = ?
                 AND expires_at > UTC_TIMESTAMP()`,
                [tokenDigest(token)]
            );

            return rows[0];
        });

        if (!user) {
            return res.status(401).json({
                detail: "Sign in required"
            });
        }

        req.user = User.parse({
            ...user,
            id: Number(user.id)
        });

        next();

    } catch (error) {
        next(error);
    }
}

// Check administrator permissions
function requireAdmin(req, res, next) {
    if (req.user.role !== "admin") {
        return res.status(403).json({
            detail: "Administrator access required"
        });
    }

    next();
}

async function createSession(connection, userId, req) {
    // Generate a new session token
    const token = crypto.randomBytes(32)
        .toString("base64url");

    const oldToken = req.cookies?.[SESSION_COOKIE];

    const expires = new Date(
        Date.now() + SESSION_DURATION
    );

    // Delete the old session
    if (oldToken) {
        await connection.query(
            "DELETE FROM auth_sessions WHERE token_hash = ?",
            [tokenDigest(oldToken)]
        );
    }

    // Save the new session
    await connection.query(
        `INSERT INTO auth_sessions
         (token_hash, user_id, expires_at)
         VALUES (?, ?, ?)`,
        [
            tokenDigest(token),
            userId,
            expires.toISOString()
                .slice(0, 23)
                .replace("T", " ")
        ]
    );
    return token;
}

function setSessionCookie(res, token) {
    // Send the session cookie
    res.cookie(SESSION_COOKIE, token, {
        maxAge: SESSION_DURATION,
        httpOnly: true,
        sameSite: "strict",
        secure: process.env.SESSION_COOKIE_SECURE === "1",
        path: "/"
    });

    res.set("Cache-Control", "no-store");
}

router.post("/register", async (req, res, next) => {
    const result = Registration.safeParse(req.body);
    if (!result.success) {
        return res.status(422).json({ detail: "Invalid credentials input" });
    }
    const data = result.data;
    if (data.password !== data.confirm_password) {
        return res.status(422).json({ detail: "Passwords do not match" });
    }

    try {
        const passwordHash = await hashPassword(data.password);
        const session = await withTransaction(async connection => {
            let created;
            try {
                created = await connection.query(
                    `INSERT INTO users (email, password_hash, role, full_name, phone)
                     VALUES (?, ?, 'customer', ?, ?)`,
                    [data.email, passwordHash, data.full_name, data.phone]
                );
            } catch (error) {
                if (error.errno === 1062) {
                    throw Object.assign(new Error("Email is already in use"), { status: 409 });
                }
                throw error;
            }
            const id = Number(created.insertId);
            const token = await createSession(connection, id, req);
            return { id, token };
        });
        setSessionCookie(res, session.token);
        return res.status(201).json({
            id: session.id, email: data.email, role: "customer", photo: null
        });
    } catch (error) {
        next(error);
    }
});

//  LOGIN ENDPOINT 

router.post("/login", async (req, res, next) => {
    const result = Credentials.safeParse(req.body);

    if (!result.success) {
        return res.status(422).json({
            detail: "Invalid credentials input"
        });
    }

    const credentials = result.data;

    try {
        // Find the user account
        const account = await withTransaction(async (connection) => {
            const rows = await connection.query(
                "SELECT id, password_hash FROM users WHERE email = ?",
                [credentials.email]
            );

            return rows[0];
        });

        // Prepare password verification
        let salt = Buffer.alloc(16);
        let expected = Buffer.alloc(64);

        if (account) {
            const [, saltHex, digestHex] =
                account.password_hash.split("$");

            salt = Buffer.from(saltHex, "hex");
            expected = Buffer.from(digestHex, "hex");
        }

        // Verify the password
        const actual = await deriveKey(
            credentials.password,
            salt
        );

        if (!crypto.timingSafeEqual(actual, expected) || !account) {
            return res.status(401).json({
                detail: "Invalid email or password"
            });
        }

        // Delete expired sessions
        await withTransaction(async (connection) => {
            await connection.query(
                "DELETE FROM auth_sessions WHERE expires_at <= UTC_TIMESTAMP()"
            );
        });

        // Lock the account and save the new session
        const token = await withTransaction(async (connection) => {
            const rows = await connection.query(
                "SELECT password_hash FROM users WHERE id = ? FOR UPDATE",
                [account.id]
            );

            const locked = rows[0];

            if (!locked || locked.password_hash !== account.password_hash) {
                const error = new Error("Invalid email or password");
                error.status = 401;
                throw error;
            }

            return createSession(connection, account.id, req);
        });

        setSessionCookie(res, token);
        return res.status(204).end();

    } catch (error) {
        next(error);
    }
});



// Read the user's profile photo
async function readPhoto(connection, userId) {
    const rows = await connection.query(
        `SELECT data FROM profile_image_chunks
         WHERE user_id = ?
         ORDER BY chunk_index`,
        [userId]
    );

    const photo = Buffer.concat(
        rows.map(row => row.data)
    );

    return photo.length > 0
        ? photo.toString("base64")
        : null;
}

//
function decodePhoto(value) {

    const photo = Buffer.from(value ,"base64");

    if(photo.toString("base64") !== value){
        const error = new Error("Choose a valid profile photo");
        error.status = 422;
        throw error;
    }

    const isJPEG = photo.subarray(0,3).equals(Buffer.from([0xff, 0xd8, 0xff]));
    const isPNG = photo.subarray(0,8).equals(Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]));
    const isWebP = photo.subarray(0, 4).toString() === "RIFF" && photo.subarray(8, 12).toString() === "WEBP";

    const supportedFormat = isJPEG || isPNG || isWebP ;

    if (!supportedFormat || photo.length > MAX_PROFILE_IMAGE_BYTES) {

        const error = new Error("Choose a JPEG, PNG or WebP photo up to 2 MB");
        error.status = 422;
        throw error;

    }

    return photo;

}

// Get the currently authenticated user
router.get("/me", currentUser, async (req, res, next) => {
    try {
        const photo = await withTransaction(async (connection) => {
            return await readPhoto(connection, req.user.id);
        });

        res.set("Cache-Control", "no-store");

        return res.json({
            ...req.user,
            photo
        });

    } catch (error) {
        next(error);
    }
});

//Get User Profile
router.get("/profile", currentUser, async (req, res, next) => {
    try {
        const profile = await withTransaction(
            async (connection) => {
                //Get the info from dataBase
                const rows = await connection.query(
                    `SELECT email, full_name, phone
                    FROM users
                    WHERE id = ?`,
                    [req.user.id]
                );
                //Get first user Profile from the query array
                const profile = rows[0];

                if(!profile){
                    //if not in dataBase
                    const error = new Error("Sign in required");
                    error.status = 401;
                    throw error;
                }
                //Get profile Picture
                profile.photo = await readPhoto(
                    connection ,
                    req.user.id
                );

                return profile;
        }
    );
    
        res.set("Cache-Control", "no-store");

        return res.json(Profile.parse(profile));

    } catch (error) {
        next(error);
    }
});

router.put("/profile", currentUser, async (req, res, next) => {

    const result = ProfileEdit.safeParse(req.body);

    if(!result.success){
        return res.status(422).json({
            detail: "Invalid credentials input"
        });
    }

    const profile = result.data;
    try{
        const photo = profile.photo !== null ? decodePhoto(profile.photo): null ;

        const savedPhoto = await withTransaction(
            async (connection) => {
                const updated = await connection.query(
                    "UPDATE users SET full_name = ?, phone = ? WHERE id = ?",
                    [profile.full_name, profile.phone, req.user.id]
                );
                if(updated.affectedRows === 0){
                    const error = new Error("Sign in required");
                    error.status = 401;
                    throw error;
                }
                if(photo !== null){
                    await connection.query(
                        'DELETE FROM profile_image_chunks WHERE user_id =?',
                        [req.user.id]

                    );

                    let index = 0;
                    for (let offset = 0; offset < photo.length; offset += IMAGE_CHUNK_BYTES) {
                        const chunk = photo.subarray(offset, offset + IMAGE_CHUNK_BYTES);
                        await connection.query('INSERT INTO profile_image_chunks (user_id , chunk_index , data) VALUES (? , ? , ? )',
                            [req.user.id,index,chunk]
                        );
                        index++;
                    }

                }
                return await readPhoto(connection,req.user.id);
            }
        );

        res.set("Cache-Control", "no-store");
         return res.json(Profile.parse({
            email: req.user.email,
            full_name: profile.full_name,
            phone: profile.phone,
            photo: savedPhoto
        }));

    }catch(error){
        next(error);
    }

})

//CLEAR SESSION
function clearSessionCookie(res) {
    res.clearCookie(SESSION_COOKIE, {
        httpOnly: true,
        sameSite: "strict",
        secure: process.env.SESSION_COOKIE_SECURE === "1",
        path: "/"
    });

    res.set("Cache-Control", "no-store");
}

// Change the user's password
router.post("/password", currentUser, async (req, res, next) => {

    const result = PasswordChange.safeParse(req.body);

    if (!result.success) {
        return res.status(422).json({
            detail: "Invalid credentials input"
        });
    }

    const change = result.data;

    try {
        await withTransaction(async (connection) => {

            const accounts = await connection.query(
                `SELECT password_hash
                 FROM users
                 WHERE id = ?
                 FOR UPDATE`,
                [req.user.id]
            );

            const account = accounts[0];

            const sessions = await connection.query(
                `SELECT user_id
                 FROM auth_sessions
                 WHERE token_hash = ?
                 AND user_id = ?
                 AND expires_at > UTC_TIMESTAMP()
                 FOR UPDATE`,
                [
                    tokenDigest(req.cookies[SESSION_COOKIE]),
                    req.user.id
                ]
            );

            if (!account || !sessions[0]) {
                const error = new Error("Sign in required");
                error.status = 401;
                throw error;
            }

            const [, saltHex, expectedHex] =
                account.password_hash.split("$");

            const salt = Buffer.from(saltHex, "hex");
            const expected = Buffer.from(expectedHex, "hex");

            const actual = await deriveKey(
                change.current_password,
                salt
            );

            if (!crypto.timingSafeEqual(actual, expected)) {
                const error = new Error(
                    "Incorrect current password"
                );
                error.status = 403;
                throw error;
            }

            const newHash = await hashPassword(
                change.new_password
            );

            await connection.query(
                `UPDATE users
                 SET password_hash = ?
                 WHERE id = ?`,
                [newHash, req.user.id]
            );

            await connection.query(
                `DELETE FROM auth_sessions
                 WHERE user_id = ?`,
                [req.user.id]
            );
        });

        clearSessionCookie(res);

        return res.status(204).end();

    } catch (error) {
        next(error);
    }
});
// Log out the user
router.post("/logout", async (req, res, next) => {

    const token = req.cookies?.[SESSION_COOKIE];

    try {
        if (token) {
            await withTransaction(async (connection) => {

                await connection.query(
                    `DELETE FROM auth_sessions
                     WHERE token_hash = ?`,
                    [tokenDigest(token)]
                );

            });
        }

        clearSessionCookie(res);

        return res.status(204).end();

    } catch (error) {
        next(error);
    }
});




//  EXPORTS

module.exports = {
    hashPassword,
    router,
    currentUser,
    requireAdmin,
    LOCAL_ORIGINS
};